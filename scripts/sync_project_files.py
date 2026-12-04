#!/usr/bin/env python3
"""把 boringNotch/features/ 下的 Swift 文件注册进 Xcode 工程。

Xcode 15+ 的 PBXFileSystemSynchronizedRootGroup 只覆盖了 private 目录，
新增的 feature 目录需要显式登记 PBXFileReference / PBXBuildFile。

用法：python3 scripts/sync_project_files.py
"""
import pathlib
import re
import subprocess
import sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PBXPROJ = ROOT / "boringNotch.xcodeproj" / "project.pbxproj"
FEATURES_DIR = ROOT / "boringNotch" / "features"

# 用于生成 24 位十六进制 ID 的稳定种子，保证重复运行不会产生重复 ID
SEED = "islet-feature-file"


def make_id(name: str, taken: set[str]) -> str:
    """根据名字生成一个稳定且不冲突的 24 位十六进制 ID。"""
    import hashlib

    digest = hashlib.sha256(f"{SEED}:{name}".encode()).hexdigest().upper()
    candidate = digest[:24]
    salt = 0
    while candidate in taken:
        salt += 1
        candidate = hashlib.sha256(f"{SEED}:{name}:{salt}".encode()).hexdigest().upper()[:24]
    taken.add(candidate)
    return candidate


def collect_existing_ids(text: str) -> set[str]:
    return set(re.findall(r"\b([0-9A-F]{24})\b", text))


def main() -> int:
    if not FEATURES_DIR.exists():
        print("features 目录不存在，无需同步")
        return 0

    text = PBXPROJ.read_text(encoding="utf-8")

    # 收集 features 下所有 swift 文件（按目录分组）
    groups: dict[str, list[pathlib.Path]] = {}
    for path in sorted(FEATURES_DIR.rglob("*.swift")):
        relative = path.relative_to(FEATURES_DIR)
        group_name = relative.parts[0] if len(relative.parts) > 1 else ""
        groups.setdefault(group_name, []).append(path)

    taken = collect_existing_ids(text)

    # 已经登记过的文件跳过
    already = set(re.findall(r"/\* (\S+\.swift) \*/ = \{isa = PBXFileReference", text))

    new_files: list[tuple[str, str, str]] = []  # (fileName, fileId, buildId)
    for group_name, paths in groups.items():
        for path in paths:
            if path.name in already:
                continue
            file_id = make_id(path.name, taken)
            build_id = make_id(path.name + "-build", taken)
            new_files.append((path.name, file_id, build_id))

    if not new_files:
        print("所有 feature 文件均已登记，无需改动")
        return 0

    # 1) PBXBuildFile 条目
    build_lines = "\n".join(
        f'\t\t{build_id} /* {name} in Sources */ = {{isa = PBXBuildFile; fileRef = {file_id} /* {name} */; }};'
        for name, file_id, build_id in new_files
    )
    text = text.replace(
        "/* End PBXBuildFile section */",
        build_lines + "\n/* End PBXBuildFile section */",
    )

    # 2) PBXFileReference 条目
    ref_lines = "\n".join(
        f'\t\t{file_id} /* {name} */ = {{isa = PBXFileReference; lastKnownFileType = sourcecode.swift; path = {name}; sourceTree = "<group>"; }};'
        for name, file_id, _ in new_files
    )
    text = text.replace(
        "/* End PBXFileReference section */",
        ref_lines + "\n/* End PBXFileReference section */",
    )

    # 3) 为每个子目录建立 PBXGroup；features 本身也是一个 group
    group_ids: dict[str, str] = {}
    group_defs: list[str] = []
    for group_name in groups:
        if not group_name:
            continue
        group_ids[group_name] = make_id(f"group-{group_name}", taken)

    for group_name, group_id in group_ids.items():
        children = "\n".join(
            f'\t\t\t\t{file_id} /* {path.name} */,'
            for path in groups[group_name]
            for name, file_id, _ in new_files
            if name == path.name
        )
        group_defs.append(
            f"""\t\t{group_id} /* {group_name} */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{children}
\t\t\t);
\t\t\tpath = {group_name};
\t\t\tsourceTree = "<group>";
\t\t}};"""
        )

    features_id = make_id("group-features", taken)
    features_children = "\n".join(
        f'\t\t\t\t{group_ids[name]} /* {name} */,' for name in group_ids
    )
    group_defs.append(
        f"""\t\t{features_id} /* features */ = {{
\t\t\tisa = PBXGroup;
\t\t\tchildren = (
{features_children}
\t\t\t);
\t\t\tpath = features;
\t\t\tsourceTree = "<group>";
\t\t}};"""
    )

    text = text.replace(
        "/* End PBXGroup section */",
        "\n".join(group_defs) + "\n/* End PBXGroup section */",
    )

    # 4) 把 features group 挂到主 group（boringNotch）下
    anchor = "\t\t\t\t112FB72F2CCF12CC0015238C /* private */,\n"
    if anchor in text:
        text = text.replace(
            anchor,
            anchor + f"\t\t\t\t{features_id} /* features */,\n",
            1,
        )
    else:
        print("::error::找不到主 group 的挂载点", file=sys.stderr)
        return 1

    # 5) 加入 Sources 编译阶段（boringNotch 主 target 的 Sources 阶段）
    #    XPC helper 也有一个空的 Sources 阶段，需要按内容定位到主 target 的那个。
    #    注意：必须匹配到每个 phase 自己的完整尾部（runOnlyForDeploymentPostprocessing + };），
    #    否则空 phase 的闭合 ");" 会让懒惰匹配一路跨进下一个 phase（历史 bug：
    #    feature 文件因此被登记进了 XPC Helper target）。
    phase_pattern = re.compile(
        r"(\n\t\t[0-9A-F]{24} /\* Sources \*/ = \{\n\t\t\tisa = PBXSourcesBuildPhase;\n"
        r"\t\t\tbuildActionMask = 2147483647;\n\t\t\tfiles = \(\n)"
        r"(.*?)"
        r"\t\t\t\);\n\t\t\trunOnlyForDeploymentPostprocessing = 0;\n\t\t\};",
        re.DOTALL,
    )
    target_anchor = None
    for match in phase_pattern.finditer(text):
        # 只看这个 phase 自己的 files 列表内容
        if "OpenNotchHUD.swift in Sources" in match.group(2):
            target_anchor = match.group(1)
            break

    if target_anchor is None:
        print("::error::找不到 boringNotch 的 Sources 编译阶段", file=sys.stderr)
        return 1

    build_entries = "".join(
        f"\t\t\t\t{build_id} /* {name} in Sources */,\n"
        for name, _, build_id in new_files
    )
    if target_anchor not in text:
        print("::error::Sources 编译阶段锚点丢失", file=sys.stderr)
        return 1
    text = text.replace(target_anchor, target_anchor + build_entries, 1)

    PBXPROJ.write_text(text, encoding="utf-8")

    print(f"已登记 {len(new_files)} 个 feature 文件：")
    for name, _, _ in new_files:
        print("  -", name)
    return 0


if __name__ == "__main__":
    sys.exit(main())
