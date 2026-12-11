//
//  main.swift
//  BoringNotchXPCHelper
//
//  Created by Alexander on 2025-11-16.
//

import Foundation

class ServiceDelegate: NSObject, NSXPCListenerDelegate {
    
    /// This method is where the NSXPCListener configures, accepts, and resumes a new incoming NSXPCConnection.
    func listener(_ listener: NSXPCListener, shouldAcceptNewConnection newConnection: NSXPCConnection) -> Bool {

        // ad-hoc 签名没有 designated requirement 可用，先校验对端身份：
        // 只接受本 app 主进程（否则本地任意进程都能连进来触发 TCC 授权弹窗/改屏幕亮度）
        guard Self.clientIsHostApp(newConnection) else {
            newConnection.invalidate()
            return false
        }

        
        // Configure the connection.
        // First, set the interface that the exported object implements.
        newConnection.exportedInterface = NSXPCInterface(with: (any BoringNotchXPCHelperProtocol).self)
        
        // Next, set the object that the connection exports. All messages sent on the connection to this service will be sent to the exported object to handle. The connection retains the exported object.
        let exportedObject = BoringNotchXPCHelper()
        newConnection.exportedObject = exportedObject
        
        // Resuming the connection allows the system to deliver more incoming messages.
        newConnection.resume()
        
        // Returning true from this method tells the system that you have accepted this connection. If you want to reject the connection for some reason, call invalidate() on the connection and return false.
        return true
    }
    /// 校验连接来自本 app 主二进程：XPC 服务位于
    /// …/Islet.app/Contents/XPCServices/BoringNotchXPCHelper.xpc，
    /// 主程序在 …/Islet.app/Contents/MacOS/Islet。
    /// audit token → pid → 可执行路径比对（pid 复用竞态在本威胁模型下可接受）。
    private static func clientIsHostApp(_ connection: NSXPCConnection) -> Bool {
        // Bundle.main.bundleURL 在 XPC 服务里指向 …/Contents/XPCServices/X.xpc，
        // 向上走到 Contents 才是 app 的根（旧实现只删一层，落到 XPCServices，
        // 结果永远比对不上 → 所有 XPC 调用被 listener 拒绝）。
        var contents = Bundle.main.bundleURL.resolvingSymlinksInPath()
        while contents.lastPathComponent != "Contents", contents.pathComponents.count > 1 {
            contents.deleteLastPathComponent()
        }
        let hostPath = contents
            .appendingPathComponent("MacOS")
            .appendingPathComponent("Islet")
            .path

        // NSXPCConnection.auditToken 非公开 API；processIdentifier 为参考值，
        // 结合可执行路径比对足以挡住按服务名误连/滥连的本地进程
        let pid = connection.processIdentifier
        guard pid > 0 else { return false }
        var buffer = [CChar](repeating: 0, count: 4096)  // PROC_PIDPATHINFO_MAXSIZE
        let length = proc_pidpath(Int32(pid), &buffer, UInt32(buffer.count))
        guard length > 0 else { return false }
        return String(cString: buffer) == hostPath
    }

}

// Create the delegate for the service.
let delegate = ServiceDelegate()

// Set up the one NSXPCListener for this service. It will handle all incoming connections.
let listener = NSXPCListener.service()
listener.delegate = delegate

// Resuming the serviceListener starts this service. This method does not return.
listener.resume()
