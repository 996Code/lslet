//
//  DeviceManager.swift
//  Islet · 设备卡片
//
//  设备信息采样器：CPU 占用（mach）、内存（host_statistics64）、GPU 占用
//  （IOAccelerator 注册表）、温度（SMC）、磁盘（statfs）。每 2 秒采样一次。
//

import Defaults
import Foundation
import IOKit
import Metal

// MARK: - 指标定义

/// 设备卡可选指标（勾选显示，最多 4 个）。
enum DeviceMetric: String, CaseIterable, Identifiable {
    case cpu = "cpu"
    case memory = "memory"
    case gpu = "gpu"
    case disk = "disk"
    case network = "network"
    case battery = "battery"
    case ip = "ip"
    case traffic = "traffic"

    var id: String { rawValue }

    var label: String {
        switch self {
        case .cpu: return "CPU"
        case .memory: return String(localized: "Memory")
        case .gpu: return "GPU"
        case .disk: return String(localized: "Disk")
        case .network: return String(localized: "Network")
        case .battery: return String(localized: "Battery")
        case .ip: return String(localized: "Local IP")
        case .traffic: return String(localized: "Traffic")
        }
    }

    var icon: String {
        switch self {
        case .cpu: return "cpu"
        case .memory: return "memorychip"
        case .gpu: return "bolt.horizontal"
        case .disk: return "internaldrive"
        case .network: return "wifi"
        case .battery: return "battery.100"
        case .ip: return "wifi.router"
        case .traffic: return "arrow.up.arrow.down"
        }
    }
}

// MARK: - 快照

/// 一次采样的设备信息快照。
struct DeviceSnapshot {
    var cpuUsage: Double = 0          // 0~100
    var memoryUsed: Double = 0        // 字节
    var memoryTotal: Double = 0
    var gpuUsage: Double? = nil       // 0~100，读取失败为 nil
    var cpuTemp: Double? = nil        // ℃，SMC 不可用为 nil
    var gpuTemp: Double? = nil
    var diskUsed: Double = 0
    var diskTotal: Double = 0
    var gpuName: String = ""
    /// 系统热状态（SMC 温度不可用时的定性指标）
    var thermalState: ProcessInfo.ThermalState = .nominal
    /// 开机时长（秒）
    var uptime: TimeInterval = 0

    /// 内存使用率 0~1。
    var memoryFraction: Double {
        memoryTotal > 0 ? min(memoryUsed / memoryTotal, 1) : 0
    }

    /// 磁盘使用率 0~1。
    var diskFraction: Double {
        diskTotal > 0 ? min(diskUsed / diskTotal, 1) : 0
    }

    /// 判断两次采样是否有值得刷新的差异（按显示精度比较）。
    func almostEquals(_ other: DeviceSnapshot) -> Bool {
        Int(cpuUsage) == Int(other.cpuUsage)
            && Int(memoryUsed / 104_857_600) == Int(other.memoryUsed / 104_857_600) // 0.1GB 粒度
            && Int(gpuUsage ?? -1) == Int(other.gpuUsage ?? -1)
            && Int(diskUsed / 1_073_741_824) == Int(other.diskUsed / 1_073_741_824)
            && thermalState == other.thermalState
            && Int(uptime / 3600) == Int(other.uptime / 3600) // 开机时长按小时粒度
    }
}

// MARK: - 管理器

@MainActor
final class DeviceManager: ObservableObject {

    static let shared = DeviceManager()

    /// 采样间隔（秒）。
    private let interval: TimeInterval = 2

    @Published private(set) var snapshot = DeviceSnapshot()

    private var timer: Timer?
    /// 上一轮各核心的（已用，总）时钟节拍，用于差值计算。
    private var previousTicks: [(used: Double, total: Double)] = []
    /// 采样轮次号：防止慢轮结果晚到覆盖新轮
    private var sampleRound = 0
    private var lastAppliedRound = 0
    private var smcConnection: io_connect_t = 0
    private var observation: Defaults.Observation?

    private init() {
        snapshot.memoryTotal = Double(ProcessInfo.processInfo.physicalMemory)
        snapshot.gpuName = MTLCreateSystemDefaultDevice()?.name ?? ""

        restartIfNeeded()
        observation = Defaults.observe(.enableDeviceCard, options: []) { [weak self] _ in
            MainActor.assumeIsolated {
                self?.restartIfNeeded()
            }
        }
    }

    deinit {
        timer?.invalidate()
        if smcConnection != 0 {
            IOServiceClose(smcConnection)
        }
    }

    /// 按设置开关启停采样。
    func restartIfNeeded() {
        Defaults[.enableDeviceCard] ? start() : stop()
    }

    func start() {
        guard timer == nil else { return }
        sample()
        // .common：菜单跟踪/拖拽期间计时器不暂停
        let t = Timer(timeInterval: interval, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sample()
            }
        }
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    func stop() {
        timer?.invalidate()
        timer = nil
    }

    // MARK: - 采样

    /// IOKit/statfs 采样移后台执行，快照回主线程发布（避免主线程微卡顿）。
    func sample() {
        let base = snapshot
        let prevTicks = previousTicks
        // 轮次号：慢一轮的结果晚到时不得覆盖新一轮（CPU 差分窗口会错乱）
        sampleRound += 1
        let round = sampleRound
        // SMC 连接在主线程创建一次，读取在后台进行（IOKit 读键不便宜）
        let smc = ensureSMCConnection()
        Task.detached(priority: .utility) { [weak self] in
            var next = base
            let (cpu, ticks) = Self.sampleCPU(previousTicks: prevTicks)
            next.cpuUsage = cpu
            Self.sampleMemory(into: &next)
            next.gpuUsage = Self.sampleGPU()
            Self.sampleDisk(into: &next)
            Self.sampleTemperatures(into: &next, connection: smc)
            next.thermalState = ProcessInfo.processInfo.thermalState
            let finished = next
            let finishedTicks = ticks
            await MainActor.run { [weak self] in
                guard let self, round >= self.lastAppliedRound + 1 else { return }
                self.lastAppliedRound = round
                self.previousTicks = finishedTicks
                // 数值无实质变化时不发布，避免每 2 秒无谓的全局重绘
                if !finished.almostEquals(self.snapshot) {
                    self.snapshot = finished
                }
            }
        }
    }

    /// CPU 总占用：PROCESSOR_CPU_LOAD_INFO 相邻两轮差值（纯计算，可后台）。
    nonisolated private static func sampleCPU(
        previousTicks: [(used: Double, total: Double)]
    ) -> (Double, [(used: Double, total: Double)]) {
        var processorCount: mach_msg_type_number_t = 0
        var cpuInfo: processor_info_array_t? = nil
        var cpuInfoCount: mach_msg_type_number_t = 0
        let host = mach_host_self()
        let kr = host_processor_info(
            host, PROCESSOR_CPU_LOAD_INFO,
            &processorCount, &cpuInfo, &cpuInfoCount
        )
        defer { mach_port_deallocate(mach_task_self_, host) }
        guard kr == KERN_SUCCESS, let info = cpuInfo else {
            return (0, [])
        }
        defer {
            let size = vm_size_t(cpuInfoCount) * vm_size_t(MemoryLayout<integer_t>.stride)
            vm_deallocate(mach_task_self_, vm_address_t(bitPattern: info), size)
        }

        var ticks: [(used: Double, total: Double)] = []
        var usedDelta: Double = 0
        var totalDelta: Double = 0
        for core in 0..<Int(processorCount) {
            let base = core * Int(CPU_STATE_MAX)
            let used = Double(info[base + Int(CPU_STATE_USER)])
                + Double(info[base + Int(CPU_STATE_SYSTEM)])
                + Double(info[base + Int(CPU_STATE_NICE)])
            let total = used + Double(info[base + Int(CPU_STATE_IDLE)])
            ticks.append((used, total))
            if core < previousTicks.count {
                usedDelta += max(used - previousTicks[core].used, 0)
                totalDelta += max(total - previousTicks[core].total, 0)
            }
        }
        guard totalDelta > 0 else { return (0, ticks) }
        return (min(usedDelta / totalDelta * 100, 100), ticks)
    }

    /// 内存占用 = 活跃 + 联动 + 压缩（与活动监视器的「已使用」口径一致）。
    nonisolated private static func sampleMemory(into next: inout DeviceSnapshot) {
        var stats = vm_statistics64_data_t()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64_data_t>.size / MemoryLayout<integer_t>.size)
        let host = mach_host_self()
        let kr = withUnsafeMutablePointer(to: &stats) { statsPtr in
            statsPtr.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { intPtr in
                host_statistics64(host, HOST_VM_INFO64, intPtr, &count)
            }
        }
        mach_port_deallocate(mach_task_self_, host)
        guard kr == KERN_SUCCESS else { return }
        let pageSize = Double(vm_kernel_page_size)
        let used = (Double(stats.active_count) + Double(stats.wire_count) + Double(stats.compressor_page_count)) * pageSize
        next.memoryUsed = max(used, 0)
    }

    /// GPU 占用：IOAccelerator 注册表的 PerformanceStatistics["Device Utilization %"]。
    nonisolated private static func sampleGPU() -> Double? {
        var iterator: io_iterator_t = 0
        let matching = IOServiceMatching("IOAccelerator")
        guard IOServiceGetMatchingServices(kIOMainPortDefault, matching, &iterator) == KERN_SUCCESS else {
            return nil
        }
        defer { IOObjectRelease(iterator) }

        var utilization: Double?
        while case let service = IOIteratorNext(iterator), service != 0 {
            defer { IOObjectRelease(service) }
            var propsRef: Unmanaged<CFMutableDictionary>? = nil
            guard IORegistryEntryCreateCFProperties(service, &propsRef, kCFAllocatorDefault, 0) == KERN_SUCCESS,
                  let dict = propsRef?.takeRetainedValue() as? [String: Any],
                  let stats = dict["PerformanceStatistics"] as? [String: Any] else {
                continue
            }
            if let value = stats["Device Utilization %"] as? Int {
                utilization = Double(value)
                break
            }
            if let value = stats["Device Utilization %"] as? Double {
                utilization = value
                break
            }
        }
        guard let utilization else { return nil }
        return min(max(utilization, 0), 100)
    }

    /// 温度：SMC 常用键探测，取第一个有效读数（纯读，可后台）。
    nonisolated private static func sampleTemperatures(
        into next: inout DeviceSnapshot, connection: io_connect_t
    ) {
        next.cpuTemp = firstValidTemperature(
            keys: ["TC0P", "TC0D", "Tp01", "Tp05", "Tp09", "Tp0D", "pTRC"],
            connection: connection
        )
        next.gpuTemp = firstValidTemperature(
            keys: ["Tg05", "Tg0D", "TG0D", "TG0P"],
            connection: connection
        )
    }

    /// 磁盘：根卷占用（纯计算，可后台）。
    nonisolated private static func sampleDisk(into next: inout DeviceSnapshot) {
        var stat = statfs()
        guard statfs("/", &stat) == 0 else { return }
        let blockSize = Double(stat.f_bsize)
        let total = Double(stat.f_blocks) * blockSize
        let available = Double(stat.f_bavail) * blockSize
        next.diskTotal = total
        next.diskUsed = max(total - available, 0)
    }

    // MARK: - SMC

    /// 依次探测温度键，返回第一个落在合理区间（20~110℃）的读数。
    nonisolated private static func firstValidTemperature(
        keys: [String], connection: io_connect_t
    ) -> Double? {
        guard connection != 0 else { return nil }
        for key in keys {
            if let value = smcTemperature(key: key, connection: connection),
               value >= 20, value <= 110 {
                return value
            }
        }
        return nil
    }

    private func ensureSMCConnection() -> io_connect_t {
        if smcConnection != 0 { return smcConnection }
        let service = IOServiceGetMatchingService(kIOMainPortDefault, IOServiceMatching("AppleSMC"))
        guard service != 0 else { return 0 }
        defer { IOObjectRelease(service) }
        var connection: io_connect_t = 0
        guard IOServiceOpen(service, mach_task_self_, 0, &connection) == KERN_SUCCESS else {
            return 0
        }
        smcConnection = connection
        return connection
    }

    /// 读取一个 SMC 温度键（支持 sp78 / flt 两种编码）。
    nonisolated private static func smcTemperature(key: String, connection: io_connect_t) -> Double? {
        guard key.count == 4 else { return nil }
        var input = SMCParamStruct()
        input.key = SMCParamStruct.packKey(key)
        var output = SMCParamStruct()
        var outputSize: Int = 0

        // kSMCUserClientReadKey = 2
        let kr = IOConnectCallStructMethod(
            connection, 2, &input, MemoryLayout<SMCParamStruct>.size,
            &output, &outputSize
        )
        guard kr == KERN_SUCCESS, output.result == 0 else { return nil }

        let size = Int(output.keyInfo.dataSize)
        guard size >= 2, size <= 32 else { return nil }
        let bytes = withUnsafeBytes(of: output.bytes) { Array($0.prefix(size)) }
        let type = output.keyInfo.typeString

        switch type {
        case "sp78", "fp88":
            let raw = UInt16(bytes[0]) << 8 | UInt16(bytes[1])
            return Double(Int16(bitPattern: raw)) / 256.0
        case "flt ":
            guard size >= 4 else { return nil }
            let floatBytes = (bytes[0], bytes[1], bytes[2], bytes[3])
            let value = withUnsafeBytes(of: floatBytes) { $0.load(as: Float.self) }
            return Double(value)
        default:
            return nil
        }
    }
}

// MARK: - SMC 参数结构（与 AppleSMC 用户客户端的二进制布局一致）

struct SMCVersion {
    var major: UInt8 = 0
    var minor: UInt8 = 0
    var build: UInt8 = 0
    var reserved: UInt8 = 0
    var release: UInt16 = 0
}

struct SMCLimitInfo {
    var version: UInt16 = 0
    var cpuLimit: UInt16 = 0
    var gpuLimit: UInt16 = 0
    var memLimit: UInt16 = 0
}

struct SMCKeyInfoData {
    var dataSize: IOByteCount32 = 0
    var dataType: UInt32 = 0
    var attributes: UInt8 = 0
    var pad0: UInt8 = 0
    var pad1: UInt8 = 0
    var pad2: UInt8 = 0

    /// dataType 的四个字符（如 "sp78"）。
    var typeString: String {
        let chars = withUnsafeBytes(of: dataType.bigEndian) { buffer in
            buffer.map { Character(UnicodeScalar($0)) }
        }
        return String(chars)
    }
}

struct SMCBytes {
    var b0: UInt8 = 0, b1: UInt8 = 0, b2: UInt8 = 0, b3: UInt8 = 0
    var b4: UInt8 = 0, b5: UInt8 = 0, b6: UInt8 = 0, b7: UInt8 = 0
    var b8: UInt8 = 0, b9: UInt8 = 0, b10: UInt8 = 0, b11: UInt8 = 0
    var b12: UInt8 = 0, b13: UInt8 = 0, b14: UInt8 = 0, b15: UInt8 = 0
    var b16: UInt8 = 0, b17: UInt8 = 0, b18: UInt8 = 0, b19: UInt8 = 0
    var b20: UInt8 = 0, b21: UInt8 = 0, b22: UInt8 = 0, b23: UInt8 = 0
    var b24: UInt8 = 0, b25: UInt8 = 0, b26: UInt8 = 0, b27: UInt8 = 0
    var b28: UInt8 = 0, b29: UInt8 = 0, b30: UInt8 = 0, b31: UInt8 = 0
}

struct SMCParamStruct {
    var key: UInt32 = 0
    var vers = SMCVersion()
    var limitInfo = SMCLimitInfo()
    var keyInfo = SMCKeyInfoData()
    var result: UInt8 = 0
    var status: UInt8 = 0
    var data8: UInt8 = 0
    var data32: UInt32 = 0
    var bytes = SMCBytes()

    /// 's' 'p' '7' '8' → UInt32（大端打包）。
    static func packKey(_ key: String) -> UInt32 {
        let chars = Array(key.utf8.prefix(4))
        guard chars.count == 4 else { return 0 }
        return (UInt32(chars[0]) << 24)
            | (UInt32(chars[1]) << 16)
            | (UInt32(chars[2]) << 8)
            | UInt32(chars[3])
    }
}
