#!/usr/bin/env python3
"""把 boringNotch/features/ 与 boringNotch/extensions/ 下的 Swift 文件注册进 Xcode 工程。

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
EXTENSIONS_DIR = ROOT / "boringNotch" / "extensions"
COMPONENTS_DIR = ROOT / "boringNotch" / "components"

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

    # extensions 目录是平铺的（PBXGroup path = extensions），
    # 新增的 extensions/*.swift 也要登记，否则不会进编译
    if EXTENSIONS_DIR.exists():
        groups.setdefault("extensions", [])
        groups["extensions"] += sorted(EXTENSIONS_DIR.glob("*.swift"))

    # components 下的新文件同样要登记（历史坑：IsletSettingsUI.swift 在
    # components/Settings 里，脚本没扫 components 就永远不会进编译）。
    # 组件目录结构与 features 相同：components/<子目录>/*.swift
    if COMPONENTS_DIR.exists():
        for path in sorted(COMPONENTS_DIR.rglob("*.swift")):
            relative = path.relative_to(COMPONENTS_DIR)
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

    # 3) 复用既有的 features group 与各子目录 group——
    #    旧版每次运行都整棵新建 features 树再挂到主组，导致工程里
    #    features group 增殖出 9 棵（同目录多份解析），已人工归并。
    #    新逻辑：已有同名子组就把新文件追加进它的 children；子组或
    #    features 树缺失时才创建对应的新 group。
    features_match = re.search(r'^\t\t([0-9A-F]{24}) /\* features \*/ = \{', text, re.M)
    features_id = features_match.group(1) if features_match else make_id("group-features", taken)

    def file_line(name: str, file_id: str) -> str:
        return f"\t\t\t\t{file_id} /* {name} */,\n"

    group_defs: list[str] = []
    new_subgroup_refs: list[str] = []  # 需要挂进 features children 的新子组行
    for group_name in groups:
        if not group_name:
            continue
        new_in_group = [
            (name, file_id) for name, file_id, _ in new_files
            if any(path.name == name for path in groups[group_name])
        ]
        if not new_in_group:
            continue

        # 找既有同名子组（children + path = <group_name> 的 PBXGroup）
        pat = re.compile(
            r'^\t\t([0-9A-F]{24}) /\* ' + re.escape(group_name) + r' \*/ = \{\n'
            r'\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n(.*?)\t\t\t\);\n'
            r'\t\t\tpath = ' + re.escape(group_name) + r';',
            re.S | re.M,
        )
        gm = pat.search(text)
        if gm:
            # 追加到既有子组的 children：插在捕获组 2（现有 children 内容）之后、
            # "\t\t\t);" 闭合行之前——end(2) 正是插入点
            closing = gm.end(2)
            addition = "".join(file_line(name, fid) for name, fid in new_in_group)
            text = text[:closing] + addition + text[closing:]
        else:
            group_id = make_id(f"group-{group_name}", taken)
            children = "".join(file_line(name, fid) for name, fid in new_in_group)
            group_defs.append(
                f"\t\t{group_id} /* {group_name} */ = {{\n"
                f"\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                f"{children}"
                f"\t\t\t);\n\t\t\tpath = {group_name};\n\t\t\tsourceTree = \"<group>\";\n\t\t}};"
            )
            new_subgroup_refs.append(f"\t\t\t\t{group_id} /* {group_name} */,\n")

    if group_defs:
        text = text.replace(
            "/* End PBXGroup section */",
            "\n".join(group_defs) + "\n/* End PBXGroup section */",
        )

    # 4) 新子组挂到 features group 的 children；features 树本身缺失才整棵新建
    if new_subgroup_refs:
        if features_match:
            fm = re.search(
                r'^\t\t' + features_id + r' /\* features \*/ = \{\n'
                r'\t\t\tisa = PBXGroup;\n\t\t\tchildren = \(\n',
                text, re.M,
            )
            if fm is None:
                print("::error::features group 结构异常", file=sys.stderr)
                return 1
            insertion = fm.end()
            text = text[:insertion] + "".join(new_subgroup_refs) + text[insertion:]
        else:
            # features 树不存在（首次）：整棵新建并挂到主组
            group_defs = [
                f"\t\t{features_id} /* features */ = {{\n"
                f"\t\t\tisa = PBXGroup;\n\t\t\tchildren = (\n"
                + "".join(new_subgroup_refs)
                + "\t\t\t);\n\t\t\tpath = features;\n\t\t\tsourceTree = \"<group>\";\n\t\t}};"
            ]
            text = text.replace(
                "/* End PBXGroup section */",
                "\n".join(group_defs) + "\n/* End PBXGroup section */",
            )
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
