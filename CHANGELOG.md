# 变更记录

## v1.0.0 — 2026-12-10

首个公开版本，对应规范 v1.2.4。

收录：

- 规范正文 `docs/31-UI设计规范.md`：规则语言（必须/默认/可选）、§0.1 规则编号、色彩与主题、字体与尺度、应用结构与响应式、页面模板、组件、业务状态、文案与数据、无障碍、图标与输出物、维护，附录 A 为 UGOS 风格吸收层，附录 B 为 Web Interface Guidelines 覆盖对照。
- 设计变量 `shared/ui/tokens.css`：颜色、语义色、排版、间距、圆角、控件与行高、命中区、弹窗、图标、断点、层级、阴影、图表色、打印覆盖，浅色与深色两组。
- 组件层 `shared/ui/components.css`、基础层 `shared/ui/base.css`、图标注册表 `shared/ui/icons.js`、图表色板 `shared/ui/palette.json`、样例页 `shared/ui/styleguide.html`。
- 截图 `docs/ui-spec`：1440 明/暗、390 明、整页明/暗，与 v1.2.4 同批。
- 静态检查 `scripts/ui-check.ps1`、同步脚本 `scripts/sync-ui.ps1`、截图工具 `scripts/ui-shots.mjs`。

相对内部工作副本的调整：

- `ui-check.ps1` 增加不依赖应用目录的默认模式；应用检查改为通过 `-Www` 指定目录，可给多个。
- `sync-ui.ps1` 改为 `-Target` 指定目标目录，去掉对固定应用名与内部目录布局的隐含依赖。
- 规范 §11 与 `tokens.css` 头部去掉内部工程路径、打包脚本与内部应用名，改为本仓的校验与维护说明。
- 附录 A 引用的内部调研文档，改为公开版 `docs/33-官方资料要点.md`。
- 补充 MIT / CC BY 4.0 许可、`NOTICE.md` 来源声明、本变更记录与 `.gitignore`。

已知事项：

- 迁移别名（`--blue / --blue-dark / --blue-soft / --card / --fg / --muted / --focus / --control / --radius / --font / --shadow / --ok / --err / --control-touch`）仍保留，按规范 §11 在 v1.3.0 前删除；`ui-check` 会统计使用量。
- 样例页截图只覆盖 styleguide 一页，不含真实应用页示例。
