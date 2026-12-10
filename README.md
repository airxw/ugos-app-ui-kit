# ugos-app-ui-kit

UGOS Pro 第三方应用的 UI 基线：设计变量、组件层、规范正文与静态检查脚本。

面向在绿联 NAS 的 UGOS Pro 上开发 Web 型应用的开发者。目标不是做出「像官方」的界面，而是在不仿冒官方的前提下，让应用与系统保持同一套视觉与交互语言。

- 规范版本：**v1.2.4**（2026-12-10）
- 仓库版本：v1.0.0（首次公开发布，对应规范 v1.2.4）
- 仓库地址：https://github.com/airxw/ugos-app-ui-kit
- 作者：air_xw（夕山君）
- 许可：代码 MIT，文档与截图 CC BY 4.0，见[许可](#许可)
- 非官方项目，与绿联科技无隶属、无背书关系，见[边界](#边界)

## 内容

| 路径 | 内容 |
|---|---|
| [docs/31-UI设计规范.md](docs/31-UI设计规范.md) | 规范正文：规范语言与符合性、规则编号、色彩与主题、字体与尺度、应用结构与响应式、页面模板、组件、业务状态、文案与数据、无障碍、图标与输出物、维护；附录 A 为 UGOS 风格吸收层，附录 B 为 Web Interface Guidelines 覆盖对照 |
| [docs/33-官方资料要点.md](docs/33-官方资料要点.md) | 官方开发资料的入口、硬约束与来源索引（社区整理，不替代官方文档） |
| [shared/ui/tokens.css](shared/ui/tokens.css) | 设计变量唯一源：颜色、语义色、排版、间距、圆角、控件与行高、命中区、弹窗、图标、断点、层级、阴影、图表色、打印覆盖，浅色与深色两组 |
| [shared/ui/base.css](shared/ui/base.css) | 基础层：标题与文本、链接、焦点环、表单元素、触控密度、强制颜色、打印 |
| [shared/ui/components.css](shared/ui/components.css) | 组件层：按钮、字段、卡片、导航、标签页、分段、chip、徽标、表格、弹窗、抽屉、toast、notice、分页、进度、开关、菜单、面包屑、tooltip、骨架屏 |
| [shared/ui/icons.js](shared/ui/icons.js) | 图标注册表：24×24 网格、约 1.6px 描边、`currentColor` |
| [shared/ui/palette.json](shared/ui/palette.json) | 图表色板唯一源；目录与未映射类型回退中性色 7 |
| [shared/ui/styleguide.html](shared/ui/styleguide.html) | 样例页：对比度验收、字号、间距、组件状态、ARIA 示例 |
| [docs/ui-spec](docs/ui-spec) | 样例页截图：1440 明/暗、390 明、整页明/暗，与 v1.2.4 同批 |
| [scripts/sync-ui.ps1](scripts/sync-ui.ps1) | 把 `shared/ui` 复制到应用目录，`-Check` 校验副本一致 |
| [scripts/ui-check.ps1](scripts/ui-check.ps1) | 静态检查：token 结构、对比度、层级、深色同步、版本号、断点、palette 映射，可选逐应用检查 |
| [scripts/ui-shots.mjs](scripts/ui-shots.mjs) | 截图工具（CDP，无第三方依赖，需要 Node 18+ 与本机 Edge） |

## 采用深度

三种取法，按需选择，不必一次全用。

**一、只要颜色和尺寸。** 复制 `shared/ui/tokens.css` 与 `shared/ui/base.css`，在页面里按 `--text-*`、`--space-*`、`--line-*` 等变量取值。组件样式不写颜色与排版字面量。

**二、要组件。** 再加上 `shared/ui/components.css` 与 `shared/ui/icons.js`，图标用 `data-icon` 或 `UI.icon()`，状态与反馈用组件层已有的形态（notice、toast、dialog、空态）。组件的行为与状态要求见规范第 6 节。

**三、要门禁。** 再把 `scripts` 一起拿去，接入构建或提交前检查。规范里标为「必须 / 不得」的条款与 §0.1 的编号规则共同构成验收依据；`ui-check` 只覆盖能静态判定的部分。

新页面的顺序：先定用户任务、页面类型与信息优先级，再定组件与页面状态，最后取颜色和尺寸。规范第 0 节给了三条路径（新页面、组件与交互、数据与输出物）。

## 校验

```powershell
# 只查共享层（默认，不需要应用目录）
.\scripts\ui-check.ps1

# 追加逐应用检查：-Www 指向应用的 www 目录，可给多个
.\scripts\ui-check.ps1 -Www .\myapp\rootfs_common\www

# 警告按失败处理
.\scripts\ui-check.ps1 -Www .\myapp\rootfs_common\www -Strict

# 把 shared/ui 同步到应用目录；-Check 只校验不写入
.\scripts\sync-ui.ps1 -Target .\myapp\rootfs_common\www
.\scripts\sync-ui.ps1 -Target .\myapp\rootfs_common\www -Check
```

退出码：0 通过；1 存在错误（`-Strict` 下警告也计失败）。检查项与对应规则编号写在脚本输出里，编号定义见规范 §0.1。

Windows 的执行策略默认可能禁止运行 `.ps1`。两种处理：在当前会话放开一次 `Set-ExecutionPolicy -Scope Process Bypass`，或用 `powershell -ExecutionPolicy Bypass -File .\scripts\ui-check.ps1`。脚本以 UTF-8 BOM 保存，Windows PowerShell 5.1 才能正确读取其中的中文。

样例页可直接打开，无外链字体、图片和脚本，不需要本地服务器：浏览器打开 `shared/ui/styleguide.html`。

## 规则编号

规范正文把规则分为四档：`必须 / 不得`（阻断项）、`默认 / 应 / 宜`、`可选 / 可`，以及宿主约束优先的冲突处理。可检查的条目在 §0.1 编号（如 `C-06-01` 焦点环、`C-03-07` 层级 token），代码注释与检查脚本引用编号，不引用章节号。

新增规则时先复用已有角色，必要时再补编号并说明适用的组件。

## 版本与维护

- 本仓是这套规范的唯一源。`shared/ui` 的变量与组件、规范正文、样例页、截图四处版本号必须一致，`ui-check` 会校验。
- 迁移别名（`--blue / --card / --fg` 等，见规范 §11）计划在 v1.3.0 前删除，`ui-check` 统计使用量。
- 截图只对应同一提交的 CSS；CSS 改动后需重拍，旧图不作为回归基线。
- 变更记录见 [CHANGELOG.md](CHANGELOG.md)。

## 边界

- 视觉方向参考 UGOS Pro，是从官方开发文档的公开约束、官方客户端公开截图与公开资料归纳的设计基准，不是绿联官方发布的设计规范。官方未公开设计 token，细节以真机对照为准。
- 规范里的「官方硬约束」来自开发者平台的公开说明，最终以官方文档与最新公告为准，见 [docs/33-官方资料要点.md](docs/33-官方资料要点.md)。
- 本仓不包含任何官方素材（Logo、应用图标、界面截图、字体），不主张与绿联科技存在隶属或授权关系。
- 一个判断线：去掉应用名与图标后，用户还能看出这是另一个应用，而不是官方设置的另一个页面。

## 许可

- 代码：`shared/ui/*.css`、`shared/ui/icons.js`、`shared/ui/styleguide.html`、`scripts/*`，MIT，见 [LICENSE](LICENSE)。
- 文档与截图：`docs/**`、`README.md`、`NOTICE.md`、`CHANGELOG.md`，CC BY 4.0，见 [LICENSE-DOCS.md](LICENSE-DOCS.md)。
- 来源、第三方对照与 AI 辅助说明见 [NOTICE.md](NOTICE.md)。

## 贡献

缺陷与改进走仓库 issue。提规范变更时请写清四件事：问题、适用范围、保留的底线、退出条件。改 `shared/ui` 的提交需要同一批更新版本号与截图，并保证 `ui-check` 为 0 错误。
