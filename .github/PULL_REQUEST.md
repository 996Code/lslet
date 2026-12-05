## Pull Request 模板

提交 PR 前请确认：

1. 你的 PR 不是重复提交。
2. 并且：

    a. 翻译改动请直接写入 `boringNotch/Localizable.xcstrings`（英文 key + `zh-Hans` 译文），不使用外部翻译平台。

    b. 你已亲自构建并测试过改动（`python3 scripts/build_local.py`）。

3. 然后：

    a. PR 的 base 分支是 `main`。

    b. 标题简洁达意，建议使用 conventional commits 前缀（`feat:` / `fix:` / `docs:` 等）。

    c. 描述改动内容与原因；UI 改动请附截图或录屏。

    d. 关联相关 Issue，在描述里写 `closes #XXXX`（如有）。

详细贡献指南见 [CONTRIBUTING.md](../CONTRIBUTING.md)。
