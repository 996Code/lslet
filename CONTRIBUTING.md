# 参与贡献

感谢你愿意为 Islet（小岛）出力！❤️

无论是写代码、改文档、报 Bug、提需求，都欢迎。本文档帮你快速跑通贡献流程。

## 目录

- [环境准备](#环境准备)
- [提交代码](#提交代码)
- [本地化翻译](#本地化翻译)
- [新增源码文件须知](#新增源码文件须知)
- [报告 Bug](#报告-bug)
- [功能建议](#功能建议)

## 环境准备

1. **Fork 仓库**：点仓库页面右上角「Fork」。
2. **克隆你的 Fork**：

   ```bash
   git clone https://github.com/{你的用户名}/lslet.git
   cd lslet
   ```

3. **创建功能分支**（基于 `main`）：

   ```bash
   git checkout -b feature/你的功能名
   ```

   分支名用小写字母、数字、连字符，例如 `feature/lyrics-offset` 或 `fix/weather-refresh`。

4. **构建验证**：

   ```bash
   python3 scripts/build_local.py          # 一键构建
   python3 scripts/build_local.py --dmg    # 构建并打包 DMG
   ```

   环境要求见 [docs/BUILDING.md](docs/BUILDING.md)。

## 提交代码

- 提交信息使用 **conventional commits** 格式：`feat:` / `fix:` / `docs:` / `chore:` / `refactor:` 等。
- 一个提交聚焦一件事；UI 改动请在 PR 里附截图或录屏。
- PR 的 base 分支是 `main`。描述清楚「改了什么、为什么」，并关联相关 Issue（如 `Fixes #123`）。
- 提交前跑一次完整构建，确认零报错、无新警告。

## 本地化翻译

Islet 的字符串统一收在 `boringNotch/Localizable.xcstrings`：

- 新增 UI 字符串直接写英文 key，简体中文翻译进同一文件的 `zh-Hans` 条目；
- 批量翻译可走 `scripts/localize_zh_hans.py`（保持 Xcode 的 ICU 排序与序列化风格）；
- 不使用 Crowdin 等外部平台。

## 新增源码文件须知

在 `features/` 等目录新增 `.swift` 文件后，**必须**把它登记进 Xcode 工程：

```bash
python3 scripts/sync_project_files.py
```

否则命令行构建不会编译该文件（Xcode 工程不会自动拾取新文件）。

## 报告 Bug

提交 Issue 时请附上：

- 清晰的标题
- 复现步骤
- 期望行为 vs 实际行为
- 截图或报错信息（如适用）
- 环境信息：macOS 版本、App 版本、机型（Apple Silicon / Intel）

## 功能建议

- 先搜索是否已有同类 Issue；
- 说清楚使用场景与价值；
- 对替代方案保持开放讨论。

---

感谢你为 Islet 出力，让这座小岛变得更好！🎉
