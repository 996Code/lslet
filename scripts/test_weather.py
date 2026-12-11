#!/usr/bin/env python3
"""验证天气模块：Open-Meteo 真实请求 + WMO 代码映射断言。

用法：python3 scripts/test_weather.py
"""
import json
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
FEATURES = ROOT / "boringNotch" / "features" / "Weather"

SWIFT = """
import Foundation

let semaphore = DispatchSemaphore(value: 0)
Task {
    var report: [String: Any] = [:]

    do {
        let snapshot = try await OpenMeteoProvider().weather(
            latitude: 39.9042, longitude: 116.4074, days: 3
        )
        report["source"] = snapshot.source.rawValue
        report["temperature"] = snapshot.current.temperature
        report["weatherCode"] = snapshot.current.weatherCode
        report["symbol"] = snapshot.current.symbolName
        report["description"] = snapshot.current.description
        report["dailyCount"] = snapshot.daily.count
        report["dailyMax"] = snapshot.daily.map(\\.temperatureMax)
        report["dailyMin"] = snapshot.daily.map(\\.temperatureMin)
        report["dailyCodes"] = snapshot.daily.map(\\.weatherCode)
        report["pressure"] = snapshot.current.pressure
        report["visibility"] = snapshot.visibility
        report["sunrise"] = snapshot.daily.first?.sunrise?.formatted(.dateTime.hour().minute())
        report["sunset"] = snapshot.daily.first?.sunset?.formatted(.dateTime.hour().minute())
        report["uvIndexMax"] = snapshot.daily.first?.uvIndexMax
        report["precipitationProbability"] = snapshot.daily.first?.precipitationProbability
    } catch {
        report["error"] = "\\(error)"
    }

    // WMO 代码映射断言
    var mapping: [String: String] = [:]
    for code in [0, 1, 2, 3, 45, 51, 61, 65, 71, 75, 80, 95, 99] {
        mapping["\\(code)"] = WeatherSymbol.name(for: code, isDay: true) + "|" + WeatherSymbol.description(for: code)
    }
    report["mapping"] = mapping

    let data = try! JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
    print(String(data: data, encoding: .utf8)!)
    semaphore.signal()
}
semaphore.wait()
"""

EXPECTED_MAPPING = {
    "0": "sun.max.fill|晴",
    "1": "sun.min.fill|晴间多云",
    "2": "cloud.sun.fill|多云",
    "3": "cloud.fill|阴",
    "45": "cloud.fog.fill|雾",
    "51": "cloud.drizzle.fill|毛毛雨",
    "61": "cloud.rain.fill|小雨",
    "65": "cloud.rain.fill|大雨",
    "71": "cloud.snow.fill|小雪",
    "75": "cloud.snow.fill|大雪",
    "80": "cloud.heavyrain.fill|阵雨",
    "95": "cloud.bolt.rain.fill|雷阵雨",
    "99": "cloud.bolt.fill|雷阵雨伴冰雹",
}


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = pathlib.Path(tmp)
        main_path = tmpdir / "main.swift"
        main_path.write_text(SWIFT, encoding="utf-8")

        binary = tmpdir / "weather_test"
        sources = [
            str(FEATURES / "WeatherModels.swift"),
            str(FEATURES / "WeatherProviders.swift"),
            str(main_path),
        ]
        compile_result = subprocess.run(
            ["swiftc", "-o", str(binary)] + sources,
            capture_output=True,
            text=True,
        )
        if compile_result.returncode != 0:
            print("编译失败：")
            print(compile_result.stderr)
            return 1

        run_result = subprocess.run([str(binary)], capture_output=True, text=True)
        if run_result.returncode != 0:
            print("运行失败：")
            print(run_result.stderr)
            return 1

        report = json.loads(run_result.stdout)

    if "error" in report:
        print("❌ 天气请求失败：", report["error"])
        return 1

    failures = []

    def check(name, actual, expected):
        if actual != expected:
            failures.append(f"{name}: 期望 {expected!r}，实际 {actual!r}")

    check("source", report.get("source"), "openMeteo")
    check("dailyCount", report.get("dailyCount"), 3)
    check("dailyMax长度", len(report.get("dailyMax") or []), 3)
    check("dailyMin长度", len(report.get("dailyMin") or []), 3)
    check("dailyCodes长度", len(report.get("dailyCodes") or []), 3)
    check("temperature范围", -60 < (report.get("temperature") or 0) < 60, True)
    check("symbol非空", bool(report.get("symbol")), True)
    check("description非空", bool(report.get("description")), True)
    check("pressure非空", report.get("pressure") is not None, True)
    check("pressure范围", 800 < (report.get("pressure") or 0) < 1200, True)
    check("visibility非空", report.get("visibility") is not None, True)
    check("sunrise非空", bool(report.get("sunrise")), True)
    check("sunset非空", bool(report.get("sunset")), True)
    check("uvIndexMax非空", report.get("uvIndexMax") is not None, True)
    check("precipitationProbability非空", report.get("precipitationProbability") is not None, True)

    mapping = report.get("mapping") or {}
    for code, expected in EXPECTED_MAPPING.items():
        check(f"WMO {code}", mapping.get(code), expected)

    if failures:
        print("❌ 天气模块测试失败：")
        for failure in failures:
            print("  -", failure)
        return 1

    print("✅ 天气模块测试通过")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
