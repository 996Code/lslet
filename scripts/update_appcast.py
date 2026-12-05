#!/usr/bin/env python3
"""更新 Sparkle 的 appcast，供 Islet 的自动更新使用。

用法：
  python3 scripts/update_appcast.py --version 0.1.0 --dmg Release/Islet.dmg

会：
  1. 用本地 Sparkle 的 generate_appcast 生成签名过的 appcast
  2. 写回 updater/appcast.xml
  3. 打印需要在 GitHub Secrets 中配置的私钥提示
"""
import argparse
import os
import pathlib
import shutil
import subprocess
import sys
import tempfile
from typing import Optional

ROOT = pathlib.Path(__file__).resolve().parent.parent
APPCAST = ROOT / "updater" / "appcast.xml"

# 优先使用 Sparkle SPM 缓存里的工具；也可以通过环境变量指定
ENV_TOOL = "SPARKLE_GENERATE_APPCAST"


def find_generate_appcast() -> Optional[pathlib.Path]:
    override = shutil.which(ENV_TOOL) if ENV_TOOL else None
    if override:
        return pathlib.Path(override)

    # ~/.cache/sparkle 或 SPM 缓存
    candidates = list(
        pathlib.Path.home().glob("Library/Caches/org.swift.swiftpm/**/bin/generate_appcast")
    )
    candidates += list(pathlib.Path("/tmp").glob("sparkle-bin/bin/generate_appcast"))
    for candidate in candidates:
        if candidate.exists() and os.access(candidate, os.X_OK):
            return candidate
    return None


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--version", required=True, help="发布版本号，例如 0.1.0")
    parser.add_argument("--dmg", required=True, help="生成的 DMG 路径")
    parser.add_argument(
        "--base-url",
        default="https://github.com/996Code/lslet/releases/download",
        help="Release 下载目录的前缀",
    )
    parser.add_argument(
        "--channel",
        default=None,
        help="Sparkle 通道（如 beta）；stable 不需要",
    )
    args = parser.parse_args()

    tool = find_generate_appcast()
    if tool is None:
        print(
            "找不到 generate_appcast。\n"
            "  方式一：设置环境变量 SPARKLE_GENERATE_APPCAST 指向该工具\n"
            "  方式二：从 https://github.com/sparkle-project/Sparkle/releases 下载 "
            "Sparkle-<version>.tar.xz 并解压出 bin/generate_appcast",
            file=sys.stderr,
        )
        return 1

    dmg = pathlib.Path(args.dmg)
    if not dmg.exists():
        print(f"DMG 不存在：{dmg}", file=sys.stderr)
        return 1

    with tempfile.TemporaryDirectory() as tmp:
        output = pathlib.Path(tmp) / "appcast.xml"

        command = [
            str(tool),
            "--link",
            "https://github.com/996Code/lslet/releases",
            "--download-url-prefix",
            f"{args.base_url}/v{args.version}/",
            "-o",
            str(output),
        ]
        if args.channel:
            command += ["--channel", args.channel]

        command.append(str(dmg))

        print("执行：", " ".join(command))
        result = subprocess.run(command, capture_output=True, text=True)
        print(result.stdout)
        if result.returncode != 0:
            print(result.stderr, file=sys.stderr)
            return result.returncode

        APPCAST.parent.mkdir(parents=True, exist_ok=True)
        shutil.copyfile(output, APPCAST)

    print(f"✅ 已写入 {APPCAST}")
    print()
    print("接下来的步骤：")
    print("  1. 把 Sparkle 私钥导出并配置到 GitHub Secret：")
    print("     generate_keys -x sparkle_private_key.pem")
    print("     → Repository Settings → Secrets → 新建 SPARKLE_PRIVATE_KEY")
    print("  2. 打 tag 触发 CI 发布：git tag v%s && git push origin v%s" % (args.version, args.version))
    return 0


if __name__ == "__main__":
    sys.exit(main())
