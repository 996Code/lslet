#!/usr/bin/env python3
"""验证歌词模块的解析逻辑（YRC / KRC / LRC / 纯文本）。

用真实抓取到的网易云响应做断言，避免正则/时间轴改写出错。

用法：python3 scripts/test_lyric_parser.py
"""
import json
import pathlib
import subprocess
import sys
import tempfile

ROOT = pathlib.Path(__file__).resolve().parent.parent
FEATURES = ROOT / "boringNotch" / "features" / "Lyrics"

# 真实网易云返回的 yrc 片段（歌曲《屋顶》周杰伦）
YRC_SAMPLE = """[0,1000](0,1000,0) 作曲 : 周杰伦
[1000,1000](1000,1000,0) 作词 : 周杰伦
[24080,5080](24080,280,0)半(24360,210,0)夜(24570,560,0)睡(25130,300,0)不(25430,350,0)着
[29520,7750](29520,290,0)只(29810,400,0)好(30210,360,0)到(30570,350,0)屋(30920,300,0)顶"""

LRC_SAMPLE = """[ti:屋顶]
[ar:周杰伦]
[00:00.00] 作曲 : 周杰伦
[00:23.97]半夜睡不着觉把心情哼成歌
[00:29.23]只好到屋顶找另一个梦境
[01:00.60]那个人不就是我梦里"""

KRC_SAMPLE = "[24080,5080]<0,280,0>半<280,210,0>夜<490,560,0>睡<790,300,0>着"

MAIN = """
import Foundation

let yrcLines = LyricParser.parseYRC(YRC_SAMPLE)
let lrcLines = LyricParser.parseLRC(LRC_SAMPLE)
let krcLines = LyricParser.parseKRC(KRC_SAMPLE)
let plainLines = LyricParser.distributePlainText("第一行\\n第二行\\n第三行", duration: 90)

let doc = LyricDocument(
    lines: yrcLines,
    plainText: yrcLines.map(\\.displayText).joined(separator: "\\n"),
    source: .netEase,
    format: .wordLevel
)

let report: [String: Any] = [
    "yrc": [
        "count": yrcLines.count,
        "firstText": yrcLines.first?.text ?? "",
        "secondStart": yrcLines.count > 2 ? yrcLines[2].start : -1,
        "secondWords": yrcLines.count > 2 ? yrcLines[2].words.count : 0,
        "secondWordStarts": yrcLines.count > 2 ? yrcLines[2].words.map(\\.start) : [],
        "displayText": yrcLines.count > 2 ? yrcLines[2].displayText : "",
        "thirdText": yrcLines.count > 3 ? yrcLines[3].displayText : "",
    ],
    "lrc": [
        "count": lrcLines.count,
        "texts": lrcLines.map(\\.text),
        "starts": lrcLines.map(\\.start),
        "durations": lrcLines.map(\\.duration),
    ],
    "krc": [
        "count": krcLines.count,
        "text": krcLines.first?.text ?? "",
        "wordStarts": krcLines.first?.words.map(\\.start) ?? [],
    ],
    "plain": [
        "count": plainLines.count,
        "starts": plainLines.map(\\.start),
        "durations": plainLines.map(\\.duration),
    ],
    "lookup": [
        "t24_08": doc.line(at: 24.08)?.text ?? "",
        "t24_50": doc.line(at: 24.50)?.text ?? "",
        "t30_00": doc.line(at: 30.00)?.text ?? "",
        "t0_50": doc.line(at: 0.50)?.text ?? "",
    ],
    "progress": [
        "t24_20": doc.line(at: 24.20).map { doc.wordProgress(in: $0, at: 24.20) } ?? -1,
        "t24_50": doc.line(at: 24.50).map { doc.wordProgress(in: $0, at: 24.50) } ?? -1,
        "t25_00": doc.line(at: 25.00).map { doc.wordProgress(in: $0, at: 25.00) } ?? -1,
    ],
    "prefix": [
        "t24_20": doc.line(at: 24.20).map { doc.highlightedPrefix(in: $0, at: 24.20) } ?? "",
        "t24_50": doc.line(at: 24.50).map { doc.highlightedPrefix(in: $0, at: 24.50) } ?? "",
    ],
]

let data = try! JSONSerialization.data(withJSONObject: report, options: [.prettyPrinted, .sortedKeys])
print(String(data: data, encoding: .utf8)!)
"""


def approx(a: float, b: float, tol: float = 1e-6) -> bool:
    return abs(a - b) <= tol


def main() -> int:
    with tempfile.TemporaryDirectory() as tmp:
        tmpdir = pathlib.Path(tmp)
        main_path = tmpdir / "main.swift"
        main_path.write_text(
            "let YRC_SAMPLE = "
            + json.dumps(YRC_SAMPLE, ensure_ascii=False)
            + "\nlet LRC_SAMPLE = "
            + json.dumps(LRC_SAMPLE, ensure_ascii=False)
            + "\nlet KRC_SAMPLE = "
            + json.dumps(KRC_SAMPLE, ensure_ascii=False)
            + "\n"
            + MAIN,
            encoding="utf-8",
        )

        binary = tmpdir / "lyricparser_test"
        sources = [
            str(FEATURES / "LyricModels.swift"),
            str(FEATURES / "LyricParser.swift"),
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

    failures = []

    def check(name: str, actual, expected):
        if actual != expected:
            failures.append(f"{name}: 期望 {expected!r}，实际 {actual!r}")

    # --- YRC ---
    check("yrc.count", report["yrc"]["count"], 4)
    check("yrc.firstText", report["yrc"]["firstText"], "作曲 : 周杰伦")
    check("yrc.thirdText", report["yrc"]["thirdText"], "只好到屋顶")
    check("yrc.secondText", report["yrc"]["displayText"], "半夜睡不着")
    check("yrc.secondStart", approx(report["yrc"]["secondStart"], 24.08), True)
    check("yrc.secondWords", report["yrc"]["secondWords"], 5)
    check(
        "yrc.wordStarts",
        [round(v, 2) for v in report["yrc"]["secondWordStarts"]],
        [24.08, 24.36, 24.57, 25.13, 25.43],
    )
    # --- LRC ---
    check("lrc.count", report["lrc"]["count"], 4)
    check("lrc.texts", report["lrc"]["texts"], [
        "作曲 : 周杰伦",
        "半夜睡不着觉把心情哼成歌",
        "只好到屋顶找另一个梦境",
        "那个人不就是我梦里",
    ])
    check("lrc.starts", [round(v, 2) for v in report["lrc"]["starts"]], [0.0, 23.97, 29.23, 60.6])
    # 末行时长兜底为 5 秒
    check("lrc.lastDuration", approx(report["lrc"]["durations"][-1], 5.0), True)
    # 相邻行时长 = 下一行时间 - 本行时间
    check("lrc.secondDuration", approx(report["lrc"]["durations"][1], 29.23 - 23.97), True)

    # --- KRC ---
    check("krc.count", report["krc"]["count"], 1)
    check("krc.text", report["krc"]["text"], "半夜睡着")
    check(
        "krc.wordStarts",
        [round(v, 2) for v in report["krc"]["wordStarts"]],
        [24.08, 24.36, 24.57, 24.87],
    )

    # --- 纯文本均分 ---
    check("plain.count", report["plain"]["count"], 3)
    check("plain.starts", report["plain"]["starts"], [0.0, 30.0, 60.0])
    check("plain.durations", report["plain"]["durations"], [30.0, 30.0, 30.0])

    # --- 行定位 ---
    check("lookup.t0_50", report["lookup"]["t0_50"], "作曲 : 周杰伦")
    check("lookup.t24_08", report["lookup"]["t24_08"], "半夜睡不着")
    check("lookup.t24_50", report["lookup"]["t24_50"], "半夜睡不着")
    check("lookup.t30_00", report["lookup"]["t30_00"], "只好到屋顶")

    # --- 逐字进度单调递增 ---
    p1 = report["progress"]["t24_20"]
    p2 = report["progress"]["t24_50"]
    p3 = report["progress"]["t25_00"]
    check("progress.monotonic", 0 <= p1 < p2 < p3 <= 1, True)

    # --- 高亮前缀 ---
    check("prefix.t24_20", report["prefix"]["t24_20"], "半")
    check("prefix.t24_50", report["prefix"]["t24_50"], "半夜")

    if failures:
        print("❌ 歌词解析测试失败：")
        for failure in failures:
            print("  -", failure)
        return 1

    print("✅ 歌词解析测试全部通过")
    return 0


if __name__ == "__main__":
    sys.exit(main())
