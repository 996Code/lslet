#!/usr/bin/env python3
"""把 Islet 的构建与发布流程跑通一次（本地）。

本脚本完成 M0 的「干净环境按文档构建一次成功」验收：
  1. 检查 Xcode 版本与 SDK
  2. 解析 SPM 依赖
  3. Release 构建（ad-hoc 签名）
  4. 打 DMG

用法：
  python3 scripts/build_local.py            # 只构建
  python3 scripts/build_local.py --dmg      # 构建并打 DMG
"""
import argparse
import os
import pathlib
import shutil
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PROJECT_NAME = "boringNotch"
APP_NAME = "Islet"


def run(command, cwd=None, env=None):
    print(f"\n$ {' '.join(command)}")
    result = subprocess.run(command, cwd=cwd or ROOT, env=env)
    if result.returncode != 0:
        print(f"❌ 命令失败（退出码 {result.returncode}）", file=sys.stderr)
        sys.exit(result.returncode)
    return result


def sign_local():
    """用固定的本机证书重签名：辅助功能授权按签名判定，ad-hoc 每次编译都会失效。
    签的是 Release 产物——build_local.py 只产 Release，之前默认签 Debug 路径，
    Debug 目录不存在时这步静默漏签，本地跑的包一直是 ad-hoc。"""
    script = ROOT / "scripts" / "sign_local.sh"
    if script.exists():
        app = ROOT / "build" / "Build" / "Products" / "Release" / f"{APP_NAME}.app"
        run(["bash", str(script), str(app)])


def check_toolchain():
    print("== 检查工具链 ==")
    result = subprocess.run(
        ["xcodebuild", "-version"], capture_output=True, text=True
    )
    if result.returncode != 0:
        print(
            "❌ xcodebuild 不可用。当前 developer directory 可能指向 Command Line Tools。\n"
            "   修复：sudo xcode-select -s /Applications/Xcode.app",
            file=sys.stderr,
        )
        sys.exit(1)
    print(result.stdout.strip())

    version = result.stdout.splitlines()[0]
    number = version.replace("Xcode ", "")
    major = int(number.split(".")[0])
    if major < 26:
        print(
            f"❌ 需要 Xcode 26 或更高版本，当前是 {number}。",
            file=sys.stderr,
        )
        sys.exit(1)

    macos = subprocess.run(
        ["sw_vers", "-productVersion"], capture_output=True, text=True
    ).stdout.strip()
    parts = macos.split(".")
    if int(parts[0]) == 15 and int(parts[1]) < 6:
        print(f"❌ 从源码构建需要 macOS 15.6+，当前是 {macos}。", file=sys.stderr)
        sys.exit(1)
    print(f"macOS {macos}")


def resolve_packages():
    print("\n== 解析 Swift Package 依赖 ==")
    run(["xcodebuild", "-resolvePackageDependencies", "-project", f"{PROJECT_NAME}.xcodeproj"])


def build():
    print("\n== Release 构建（ad-hoc 签名）==")
    run([
        "xcodebuild", "build",
        "-project", f"{PROJECT_NAME}.xcodeproj",
        "-scheme", PROJECT_NAME,
        "-configuration", "Release",
        "-destination", "generic/platform=macOS",
        "-derivedDataPath", "build",
        "CODE_SIGN_IDENTITY=-",
        "CODE_SIGN_STYLE=Manual",
        "DEVELOPMENT_TEAM=",
        "ONLY_ACTIVE_ARCH=NO",
        "AD_HOC_CODE_SIGNING_ALLOWED=YES",
    ])


def verify_app():
    app = ROOT / "build" / "Build" / "Products" / "Release" / f"{APP_NAME}.app"
    if not app.exists():
        print(f"❌ 产物不存在：{app}", file=sys.stderr)
        sys.exit(1)

    print("\n== 校验产物 ==")
    info = app / "Contents" / "Info.plist"
    for key in ("CFBundleIdentifier", "CFBundleShortVersionString", "CFBundleExecutable"):
        value = subprocess.run(
            ["/usr/libexec/PlistBuddy", "-c", f"Print :{key}", str(info)],
            capture_output=True,
            text=True,
        ).stdout.strip()
        print(f"  {key}: {value}")

    subprocess.run(["codesign", "-dv", str(app)], check=False)


def ensure_dmg_venv(venv: pathlib.Path) -> pathlib.Path:
    """返回一个满足 dmgbuild（Python >= 3.10）的 venv 解释器。

    系统/Xcode 自带的 python3 常是 3.9，装不了 dmgbuild 1.6.7；
    有 uv 就用 `uv venv --python 3.12 --seed`，否则回退到当前解释器。
    """
    python = venv / "bin" / "python"

    if python.exists():
        result = subprocess.run(
            [str(python), "--version"], capture_output=True, text=True
        )
        parts = result.stdout.strip().split()[-1].split(".")
        if len(parts) >= 2 and (int(parts[0]), int(parts[1])) >= (3, 10):
            return python  # 已满足版本要求，复用
        shutil.rmtree(venv)

    if shutil.which("uv"):
        run(["uv", "venv", str(venv), "--python", "3.12", "--seed"])
    else:
        print(
            "⚠️ 检测到 Python < 3.10 且未安装 uv，dmgbuild 可能无法安装。\n"
            "   建议安装 uv：curl -LsSf https://astral.sh/uv/install.sh | sh",
            file=sys.stderr,
        )
        run([sys.executable, "-m", "venv", str(venv)])
    return python


def build_dmg():
    print("\n== 打包 DMG ==")
    venv = pathlib.Path("/tmp/islet-dmg-venv")
    python = ensure_dmg_venv(venv)

    requirements = ROOT / "Configuration" / "dmg" / "requirements.txt"
    run([str(python), "-m", "pip", "install", "--upgrade", "pip", "setuptools", "wheel"])
    run([str(python), "-m", "pip", "install", "--require-hashes", "-r", str(requirements)])

    script = ROOT / "Configuration" / "dmg" / "create_dmg.sh"
    script.chmod(0o755)

    release = ROOT / "Release"
    release.mkdir(exist_ok=True)

    env = dict(os.environ)
    env["PATH"] = f"{venv / 'bin'}:{env.get('PATH', '')}"

    run([
        "bash", str(script),
        f"build/Build/Products/Release/{APP_NAME}.app",
        f"Release/{APP_NAME}.dmg",
        APP_NAME,
    ], env=env)

    dmg = release / f"{APP_NAME}.dmg"
    size_mb = dmg.stat().st_size / 1024 / 1024
    print(f"\n✅ DMG 生成完成：{dmg}（{size_mb:.1f} MB）")


def main() -> int:
    parser = argparse.ArgumentParser()
    parser.add_argument("--dmg", action="store_true", help="构建后额外打包 DMG")
    parser.add_argument("--skip-toolchain-check", action="store_true")
    args = parser.parse_args()

    if not args.skip_toolchain_check:
        check_toolchain()

    resolve_packages()
    build()
    sign_local()
    verify_app()

    if args.dmg:
        build_dmg()

    print("\n✅ 构建流程完成")
    return 0


if __name__ == "__main__":
    sys.exit(main())
