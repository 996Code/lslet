#!/usr/bin/env python3
"""端到端验证歌词数据链路：网易云搜索 → 匹配 → 拉取 → 解析。

复用工程内的 Swift 源码（LyricProviders / LyricMatcher / LyricParser），
真实请求网易云公开接口，确认整条链路可用。

用法：python3 scripts/test_lyrics_pipeline.py
     python3 scripts/test_lyrics_pipeline.py --offline   # 只跑离线解析断言
"""
import json
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
FEATURES = ROOT / "boringNotch" / "features" / "Lyrics"

SWIFT = """
import Foundation

struct Pipeline {
    static func run() async {
        var report: [String: Any] = [:]

        let provider = NetEaseLyricProvider()
        let title = "屋顶"
        let artist = "周杰伦"

        do {
            let candidates = try await provider.search(title: title, artist: artist)
            report["searchCount"] = candidates.count
            report["searchTop"] = candidates.prefix(5).map {
                ["id": $0.id, "name": $0.name, "artists": $0.artistNames, "duration": $0.duration ?? 0]
            }

            guard let match = LyricMatcher.bestMatch(
                in: candidates, title: title, artist: artist, duration: 319
            ) else {
                report["error"] = "no match"
                emit(report)
                return
            }
            report["matchedId"] = match.id
            report["matchedName"] = match.name
            report["matchedArtists"] = match.artistNames

            let document = try await provider.lyrics(songID: match.id)
            report["format"] = document.format.rawValue
            report["source"] = document.source.rawValue
            report["lineCount"] = document.lines.count
            report["wordLevel"] = document.hasWordLevelTiming
            report["firstLine"] = document.lines.first?.text ?? ""
            report["secondLine"] = document.lines.count > 1 ? document.lines[1].text : ""
            report["secondLineWords"] = document.lines.count > 1 ? document.lines[1].words.count : 0
            report["maxWords"] = document.lines.map(\.words.count).max() ?? 0
            report["plainLength"] = document.plainText.count

            // 不相关歌曲必须被拒绝
            let irrelevant = LyricMatcher.bestMatch(
                in: candidates, title: "海阔天空", artist: "Beyond", duration: nil
            )
            report["rejectsIrrelevant"] = irrelevant == nil
        } catch {
            report["error"] = "\\(error)"
        }

        emit(report)
    }

    static func emit(_ report: [String: Any]) {
        let data = try! JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
        print(String(data: data, encoding: .utf8)!)
    }
}

let semaphore = DispatchSemaphore(value: 0)
Task {
    await Pipeline.run()
    semaphore.signal()
}
semaphore.wait()
"""


def run_offline_assertions(report: dict) -> list[str]:
    failures = []

    def check(name, actual, expected):
        if actual != expected:
            failures.append(f"{name}: 期望 {expected!r}，实际 {actual!r}")

    check("rejectsIrrelevant", report.get("rejectsIrrelevant"), True)
    check("matchedName", report.get("matchedName"), "屋顶")
    check("matchedArtists", report.get("matchedArtists"), "周杰伦/温岚/吴宗宪")
    check("matchedId", report.get("matchedId"), 5257138)
    check("source", report.get("source"), "netEase")
    check("wordLevel", report.get("wordLevel"), True)
    check("format", report.get("format"), "wordLevel")
    check("lineCount>4", (report.get("lineCount") or 0) > 4, True)
    check("maxWords>3", (report.get("maxWords") or 0) > 3, True)
    check("plainLength>0", (report.get("plainLength") or 0) > 0, True)

    return failures


def main() -> int:
    offline = "--offline" in sys.argv

    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = pathlib.Path(tmp)
        main_path = tmpdir / "main.swift"
        main_path.write_text(SWIFT, encoding="utf-8")

        binary = tmpdir / "lyrics_pipeline_test"
        sources = [
            str(FEATURES / "LyricModels.swift"),
            str(FEATURES / "LyricParser.swift"),
            str(FEATURES / "LyricMatcher.swift"),
            str(FEATURES / "LyricProviders.swift"),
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

        if offline:
            print("--offline：跳过联网请求")
            return 0

        run_result = subprocess.run([str(binary)], capture_output=True, text=True)
        if run_result.returncode != 0:
            print("运行失败：")
            print(run_result.stderr)
            return 1

        report = json.loads(run_result.stdout)

    if "error" in report:
        print("❌ 歌词链路失败：", report["error"])
        return 1

    failures = run_offline_assertions(report)

    if failures:
        print("❌ 歌词链路测试失败：")
        for failure in failures:
            print("  -", failure)
        print(json.dumps(report, ensure_ascii=False, indent=2))
        return 1

    print("✅ 歌词链路测试通过")
    print(json.dumps(report, ensure_ascii=False, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
