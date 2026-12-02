# 开发记录

## [2026-11-16 23:47] Ragdoll 原生应用与 ACP 对话

- **需求/问题描述**：实现已确认的历史读取、热力图、成本预算、Git 归档、原生续聊及 ACP 对话方案。
- **实际实现的功能与改动**：
  - SwiftUI 首页、7×24 热力图、项目统计、成本与预算，SQLite 历史索引和消息搜索。
  - Codex、Claude Code、dsh 原生接入；ACP 本地命令、官方目录安装与更新、认证、动态配置和历史导入。
  - Claude 普通聊天官方导出包导入；原始记录、附件和 Markdown 的自动 Git 归档，保留手工编辑与外部暂存。
  - 内置 Node 的 `.app` 打包、独立静态审查、真实启动与源码验证；具体执行结果见 `docs/VALIDATION.md`。
  - Claude 按用户要求仅完成后续代码，不继续运行测试；其真实续聊验证未完成。
- **涉及文件**：`Package.swift`、`Sources/`、`Tests/`、`runtime/`、`scripts/`、`packaging/`、`memory/`、`docs/`、`README.md` 与依赖锁定文件。
- **Git 提交**：`f762527 feat(macos): add session analytics, git archive and ACP chat`，已普通推送至 `origin/main`。提交哈希与最终验证说明由后续记录提交补记。

## [2026-11-16 23:59] 第一版新增范围设计

- **需求/问题描述**：
  > 第一版同时加入跨工具原生历史迁移、指定 Git 远端自动推送及失败重试、独立后台常驻服务。
- **实际实现的功能与改动**：
  - 记录用户确认的三项范围，编写迁移完整性、推送状态与后台调度所有权设计，并更新实施和验收记录。
  - 独立设计审阅后明确迁移最低成功范围；用户允许将不兼容的推理或工具记录完整转换为带来源标记的历史文本。
  - 产品代码尚未修改；具体实现设计待用户审阅。
  - 文档变更执行 `git diff --check`；未运行功能测试。
- **涉及文件**：`docs/superpowers/specs/2026-11-16-v1-expansion-design.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`016967d docs(v1): define migration sync and background service scope`，已普通推送至 `origin/main`；本条由后续文档提交补记。新增功能尚未实施。

---

## [2026-11-17 07:46] 修复大消息导致会话扫描卡住

- **需求/问题描述**：
  > 首页持续显示“正在读取会话…”，应用卡住。
- **实际实现的功能与改动**：
  - `RuntimeBridge` 只在新收到的数据中查找换行，按顺序拼接完整消息，避免反复扫描大消息缓冲区。
  - 新增真实助手传输回归，验证约 16 MB Unicode 正文、相邻短消息及后续响应；修复前扫描超时，修复后通过。
  - 全部 11 项 Swift 测试、release 打包、签名校验及助手自检通过。
  - 本机完整扫描 701 个 Codex 会话用时 15.6 秒，最大会话正文约 145 MB，无扫描警告；新版应用已运行，采样 CPU 约 2%。
- **涉及文件**：`Sources/RagdollCore/RuntimeBridge.swift`、`Tests/RagdollCoreTests/RuntimeBridgeTests.swift`、`README.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`98348dd fix(runtime): prevent scans stalling on large messages`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 08:35] 跨工具原生历史迁移运行时

- **需求/问题描述**：
  > 第一版支持将完整旧会话转换成目标原生历史；不兼容的工具或推理记录允许按来源保留全文。
- **实际实现的功能与改动**：
  - 增加迁移运行时入口、Codex/Claude Code/dsh 写入器、原始记录与附件保留、非覆盖发布、路径边界和来源清单。
  - Codex 与 dsh 目标通过真实恢复和续聊检查，均返回旧历史中的校验码；Claude 写入代码保留未验证状态，不运行其原生检查。
  - 修复 dsh 以错误原因结束轮次时仍返回成功的问题；真实缺失凭据检查先失败、修复后通过。
  - TypeScript 严格检查通过；明确排除 Claude 后，允许的 Node 回归 15 项通过、6 项集成检查跳过。另有两项迁移后的实际续聊检查分别通过。
  - 早先反向测试筛选意外运行一项 Claude 日志解析测试，未启动 Claude 原生对话；后续改为显式跳过规则，已记录注意事项。
- **涉及文件**：`runtime/src/migration.ts`、`runtime/src/main.ts`、`runtime/src/logs.ts`、`runtime/src/types.ts`、`runtime/src/agents.ts`、`runtime/test/migration.test.ts`、`docs/CHANGELOG.md`。
- **Git 提交**：`c82ebeb feat(migration): write native conversation history across tools`，已普通推送至 `origin/main`。

---

## [2026-11-17 09:47] 完整迁移与附件边界修正

- **需求/问题描述**：
  > 原生迁移需完整保留历史，支持再次迁移并保护源文件和已有目标。
- **实际实现的功能与改动**：
  - 附件仅从已知用户附件块和可信清单读取；项目外新引用需要文件选择器授权，工具输出中的任意 URI 不触发文件复制。
  - JSON 附件独立复制，二次迁移重新映射附件；普通消息去除协议镜像，原始审计文件单独保留。
  - 原生来源缺失原始日志时明确失败；保留已有目标与 sidecar，保持配置目录身份及迁移来源。
  - 审阅问题用真实文件回归确认 RED→GREEN；最终允许的 Node 测试 18 项通过、6 项跳过，TypeScript 检查通过。Codex/dsh 迁移后真实续聊各通过一项。
- **涉及文件**：`runtime/src/migration.ts`、`runtime/src/logs.ts`、`runtime/src/types.ts`、`runtime/test/migration.test.ts`、`docs/CHANGELOG.md`。
- **Git 提交**：`2ffdfc5 fix(migration): preserve attachments and constrain source reads`，已普通推送至 `origin/main`。

---

## [2026-11-17 09:54] 远端归档与独立后台核心

- **需求/问题描述**：
  > 自动推送指定 Git 远端，失败保留本地归档并重试；独立后台服务在 GUI 退出后继续工作。
- **实际实现的功能与改动**：
  - 普通 Git 推送、唯一目标预览、非交互认证、90 秒超时及地址脱敏；持久待推送状态允许无新提交重试。
  - 新增用户级 RagdollService、进程锁、设置重载、持久变更标记、扫描/归档/推送调度；Node 或索引故障触发非零退出及所有权释放。
  - SQLite 锁等待及迁移来源保留；打包 helper/LaunchAgent 并支持指定 `CODE_SIGN_IDENTITY`。
  - Swift 21 项测试函数通过；独立打包 helper 使用包内 Node 完成实际扫描、归档和推送。系统注册、实际启动及注销成功；外置 SSD 的系统托管完整流程受 TCC 授权限制，未记为通过。
- **涉及文件**：`Package.swift`、`Sources/RagdollCore/ArchiveSync.swift`、`Sources/RagdollCore/BackgroundService.swift`、`Sources/RagdollCore/Archive.swift`、`Sources/RagdollCore/Models.swift`、`Sources/RagdollCore/Store.swift`、`Sources/RagdollService/ServiceMain.swift`、`Tests/RagdollCoreTests/ArchiveSyncTests.swift`、`Tests/RagdollCoreTests/BackgroundServiceTests.swift`、`scripts/build.sh`、`packaging/com.oyamameek.ragdoll.service.plist`、`docs/CHANGELOG.md`。
- **Git 提交**：`17e2a9a feat(background): sync git archives from a persistent service`，已普通推送至 `origin/main`。

---

## [2026-11-17 09:57] 迁移与后台设置交付

- **需求/问题描述**：
  > 在第一版应用中提供跨工具原生迁移、远端推送与独立后台服务的完整操作入口。
- **实际实现的功能与改动**：
  - 会话迁移面板支持目标工具、项目和外部附件授权；Claude 方向标注未验证，错误在现有入口展示。
  - 远端地址及分支检查后启用，独立显示本地归档和推送结果；切换仓库停用旧目标，配置快照避免混用。
  - 系统登录项启停与状态展示，GUI/服务通过进程锁协调调度；新鲜心跳及所有者检查避免显示陈旧状态。
  - README、设计、实施及验证记录已更新；最终 Apple Development 签名 release 构建、深度签名校验、helper/内置 Node 自检通过。未执行视觉检查；系统托管下访问外置 SSD 的完整流程受 TCC 限制。
- **涉及文件**：`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/ConversationView.swift`、`Sources/Ragdoll/SettingsView.swift`、`Sources/Ragdoll/MigrationView.swift`、`README.md`、`docs/VALIDATION.md`、`docs/superpowers/`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交**：`4891b75 feat(app): expose native migration and background archive controls`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 12:56] 年度贡献式热力图

- **需求/问题描述**：
  > 按用户参考图调整热力图的呈现方式。
- **实际实现的功能与改动**：
  - 每日绿色方格按周排列为七行，显示月份、周一/三/五、五级图例与右侧年份选择，适配系统浅色和深色主题。
  - 当前年份显示截至今天的近一年，历史年份显示完整自然年；本地自然日聚合 Token，范围外日期留空，点击方格筛选当天会话。
  - 历史日期回归先因旧七日统计遗漏数据失败；修复后全部 23 项 Swift 测试通过，覆盖 DST、跨年、闰日、空数据、未来日期和用量去重。
  - release 打包、Apple Development 深度签名和助手自检通过，新版应用已重新启动。未执行截图、视觉核对或窗口交互测试。
- **涉及文件**：`Sources/Ragdoll/DashboardView.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/RagdollCore/Analytics.swift`、`Tests/RagdollCoreTests/AnalyticsTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`557d871 feat(dashboard): show annual contribution heatmap`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 13:03] 每周预算显示开关

- **需求/问题描述**：
  > 在设置中增加开关控制首页每周预算区域是否显示，默认不显示。
- **实际实现的功能与改动**：
  - 设置新增“首页”分类与“显示每周预算”开关，切换立即保存；首页仅在显式开启时显示完整预算卡片。
  - 新配置与缺少字段的旧配置均默认隐藏；关闭后保留预算金额及原有统计逻辑。
  - 配置持久化测试先因字段丢失失败，修改后全部 24 项 Swift 测试通过，覆盖旧配置兼容、SQLite 重新打开后保持开启/关闭及预算金额保留。
  - release 打包、Apple Development 深度签名与助手自检通过，新版应用已启动；未执行截图、视觉核对或窗口交互测试。
- **涉及文件**：`Sources/Ragdoll/DashboardView.swift`、`Sources/Ragdoll/SettingsView.swift`、`Sources/RagdollCore/Models.swift`、`Tests/RagdollCoreTests/StoreArchiveTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`afc5245 feat(settings): toggle weekly budget visibility`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 13:13] 热力图绿色梯度与悬停用量

- **需求/问题描述**：
  > 调浅热力图最深绿色，Token 越多绿色越浅；鼠标悬停显示当天 Token 量，参照用户提供的浮层样式。
- **实际实现的功能与改动**：
  - 浅色和深色主题统一使用 `#216e39`、`#38964b`、`#65be67`、`#9be9a8` 四档绿色，图例同步；零用量保持中性色。
  - 悬停方格显示日期与中文紧凑格式 Token，例如“10月29日 / 1.7亿 个 Token”；浮层忽略鼠标事件，保留点击筛选和可访问性。
  - 浮层位置跟随方格并限制左右边界；切换年份、项目、来源、横向滚动或离开首页时清除悬停。
  - 色板回归先失败，修改后全部 26 项 Swift 测试通过；release 打包、Apple Development 深度签名与助手自检通过，新版应用已启动。未执行截图、实际鼠标悬停或边缘定位验证。
- **涉及文件**：`Package.swift`、`Sources/Ragdoll/DashboardView.swift`、`Tests/RagdollTests/DashboardTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`memory/gotchas.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`e8fa96a fix(dashboard): lighten heatmap and show hover usage`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 13:24] 读取 Codex 会话小标题

- **需求/问题描述**：
  > 最近会话显示已有的小标题，避免显示 AGENTS.md 等前置指令。
- **实际实现的功能与改动**：
  - 每个 Codex home 扫描一次 `session_index.jsonl`，通过会话 ID 读取保存名称，首页、会话列表、搜索及归档共用；支持归档会话和不同 home。
  - 单独改名、清空名称或移除索引会更新对应会话；其他会话沿用增量指纹。缺少名称时跳过 AGENTS.md 和环境上下文，从实际提问提取摘要，保留完整消息原文。
  - 索引缺失兼容，损坏或无效记录通过既有 warning 通道报告并保留有效名称；不增加依赖或修改源日志。
  - 四项新增回归先失败，修复后 Node 测试 22 项通过、6 项跳过，TypeScript 检查通过；本机 711 个 Codex 会话中 582 个保存名称全部匹配，指令标题和 warning 均为零。
  - release 打包、Apple Development 深度签名和助手自检通过，新版应用已启动；未执行截图或窗口交互验证，未运行 Claude 测试。
  - 应用 SQLite 索引中的 555 个保存名称全部匹配；仅剩 1 条旧指令标题，其源日志均已删除且无保存名称，保留历史记录。
- **涉及文件**：`runtime/src/logs.ts`、`runtime/test/logs.test.ts`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`9e48ec8 fix(logs): read saved Codex session titles`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 13:34] 最近会话日期筛选

- **需求/问题描述**：
  > 将首页最近会话“全部”改为今天、昨日、本周、本月。
- **实际实现的功能与改动**：
  - 右上角菜单默认今天，按本地自然日、周、月和会话最后更新时间筛选，排除未来记录；无结果显示“该时段暂无会话”。
  - 先筛选后显示最近六条，保留项目、来源筛选及点击详情；日期菜单仅影响最近会话卡片。
  - 日期限制移除的反例运行中，两项回归的五个断言失败；恢复后全部 28 项 Swift 测试通过，覆盖跨月、跨年、周首、无用量会话、未来记录和 DST。
  - release 打包、Apple Development 深度签名与助手自检通过，新版应用已启动并确认进程；未执行截图或窗口交互验证。
- **涉及文件**：`Sources/Ragdoll/DashboardView.swift`、`Tests/RagdollTests/DashboardTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`621d8b0 feat(dashboard): filter recent sessions by calendar period`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 14:46] 图片独立归档与远端推送

- **需求/问题描述**：
  > 归档没有上传；用户确认公开上传，并要求由应用把 Markdown 中的图片剥离为独立文件上传。
- **实际实现的功能与改动**：
  - GUI 与后台共用归档逻辑，将可解码的内嵌图片保存为按 SHA-256 命名的独立图片，通过相对路径引用；同一会话的重复图片复用文件，正文及图片字节保留。
  - 无源文件的 events.json 同样使用图片引用；代码示例中的无效图片 URL 保留原文。图片继续受目录边界、清单摘要和手工修改保护约束。
  - 超过 50 MiB 的原始日志以确定性 gzip 无损保存，更新正文中的源文件链接，仅替换未被手工修改或外部暂存的受管理副本；源文件不变，归档文件超过 100 MiB 时明确失败。
  - 新增回归先因图片未抽离和日志未压缩失败；实现后全部 31 项 Swift 测试通过，release 打包、Apple Development 深度签名与助手自检通过。
  - 新版打包 helper 完成本机 812 个会话扫描与归档；全量校验 3,776 个受管理文件摘要，包含 1,394 个独立图片与 785 份 Markdown。原超限 Markdown 从 144,583,047 字节缩小至 1,616,677 字节；原日志 gzip 为 104,436,682 字节，解压后 SHA-256 与源文件一致。
  - 旧归档历史和数据库已建立本地恢复备份；公开归档已普通推送至 `OyamaMeek/Ragdoll_sync`，首次远端提交与本地 `c75b3ed` 一致。应用保存 `origin/main` 自动推送设置并启动新版；经纯文本辅助功能调用既有“立即归档”入口，应用归档提交 `0b25b2b4fe5128a101aaa03d4b6b8273c6d87dca` 同样自动推送成功，远端 main 完全一致且待重试标记已清除。未运行截图、视觉或 Claude 测试。
- **涉及文件**：`Sources/RagdollCore/Archive.swift`、`Sources/Ragdoll/SettingsView.swift`、`Tests/RagdollCoreTests/ArchiveImagesTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`memory/gotchas.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`287eec3 feat(archive): extract inline images into separate files`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 16:14] 首次 Git 设置与仓库优先启动

- **需求/问题描述**：
  > 第一次打开应用就要求设置 Git 仓库，后续打开优先读取仓库的数据，再检查新增数据并放入仓库。
- **实际实现的功能与改动**：
  - 首次必需选择或创建本地专用 Git 仓库；未设置时不扫描、导入或归档。已配置的仓库读取失败时可重选或重试，并停止扫描和归档。
  - GUI 和后台先从仓库恢复历史，再扫描本机新增内容并自动归档；共享 Store 拒绝较旧记录覆盖较新历史，保留尚未归档的本机数据。
  - 所有会话写入完整 events.json；旧 JSONL/gzip 复用原生日志解析，其他旧归档完整保留 Markdown 并提示消息结构限制。保留手工修改保护及既有自动推送。
  - 完整快照和旧源覆盖回归先失败、修复后通过；全部 40 项 Swift 测试通过，Node 22 项通过、6 项跳过，TypeScript 检查通过。release 打包、Apple Development 深度签名及助手自检通过。
  - 隔离应用实际读取所选仓库并自动保存，归档树核对有 787 份完整 events.json；验证实例结束后，已用原有正式数据目录和远端设置重新启动新版应用。未运行 Claude、截图或视觉检查。
- **涉及文件**：`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/RootView.swift`、`Sources/Ragdoll/SettingsView.swift`、`Sources/RagdollCore/Archive.swift`、`Sources/RagdollCore/Store.swift`、`Sources/RagdollCore/BackgroundService.swift`、`runtime/src/main.ts`、`runtime/src/logs.ts`、`Tests/RagdollCoreTests/ArchiveReadTests.swift`、`Tests/RagdollCoreTests/StoreArchiveTests.swift`、`Tests/RagdollCoreTests/BackgroundServiceTests.swift`、`Tests/RagdollTests/StartupTests.swift`、`README.md`、`docs/VALIDATION.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`。
- **Git 提交**：`7e60a35 feat(startup): require git setup and restore archive before scanning`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 16:26] 启动时立即显示主界面

- **需求/问题描述**：
  > 打开应用先显示界面，仓库读取状态可以在角落用小字显示。
- **实际实现的功能与改动**：
  - 已配置仓库时直接显示主界面和已有会话摘要，正在读取的状态显示在侧栏底部；首次尚未配置仓库时保留设置页。
  - 读取失败时保留界面与缓存，侧栏提供重试入口；读取完成前禁用刷新和导入按钮，继续保留禁止扫描和写入的保护。
  - 新回归先出现五个失败断言，修复后全部 41 项 Swift 测试通过；release 打包、Apple Development 深度签名及助手自检通过，已在原数据目录重新启动新版。未新增截图或视觉检查，未运行 Claude 实测。
- **涉及文件**：`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/RootView.swift`、`Tests/RagdollTests/StartupTests.swift`、`README.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`memory/gotchas.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`8f9280c fix(startup): show cached interface while reading archive`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 16:34] 最近会话显示日期文字

- **需求/问题描述**：
  > 每条最近会话右侧不显示几分几秒，改为今天、昨日、本周、本月。
- **实际实现的功能与改动**：
  - 按本地自然日、周、月依次显示日期文字；更早记录显示具体日期，省略时间。
  - 右上角为“全部”导航，保留最近六条、来源和项目筛选以及点击详情。
  - 两项回归先出现 11 个失败断言，修复后全部 41 项 Swift 测试通过，覆盖午夜、跨年周、夏令时及更早日期。
  - release 打包、Apple Development 深度签名及助手自检通过，已启动新版并确认进程；未新增截图或视觉检查。
- **涉及文件**：`Sources/Ragdoll/DashboardView.swift`、`Tests/RagdollTests/DashboardTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`memory/gotchas.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`0fe88f7 fix(dashboard): show calendar labels for session dates`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 20:50] GitHub Actions 自动编译发布

- **需求/问题描述**：
  > 设置一个 action 自动编译发布到 GitHub Release。
- **实际实现的功能与改动**：
  - 推送 `vX.Y.Z` 标签后，在 macOS 15 ARM64 runner 复用现有脚本生成应用，写入版本与构建编号，通过检查后发布 ZIP 和 SHA-256 校验文件。
  - 手动分支运行只保存 Actions artifact，手动标签运行发布 Release；使用内置 GITHUB_TOKEN，不覆盖已有 Release，无需新增密钥。
  - README 和发布说明明确 macOS 15+、Apple Silicon、临时签名、未公证及独立后台服务的有效签名要求。Node 校验使用系统 grep，避免依赖 CI 未安装的 rg。
  - 本机 actionlint、workflow shell 语法与四种版本准备场景通过；TypeScript 检查通过，默认 Node 21 项通过/8 项跳过，Swift 41 项通过；release 打包、ZIP 解压后的权限/架构/深度签名/内置助手及 SHA-256 校验通过。改用 grep 后官方 Node 下载包校验通过。
  - 需要本机 DeepSeek Harness 的迁移恢复与附件二次迁移测试沿用 RAGDOLL_MIGRATION_LIVE=dsh 开关，二次迁移独立为子测试，保留其他附件断言。云端默认跳过，本机显式开启后真实测试 3 项通过（含父测试）。
  - CI 单独安装固定版本 Codex 0.147.0，供迁移测试调用真实 app-server，不加入发布包。
  - CI 显式串行运行全部 Swift 测试，避免在 3 核 runner 同时启动多组后台 helper；本机串行命令 41 项测试在 20.038 秒内通过。
  - 云端 [手动构建 44085972714](https://github.com/OyamaMeek/Ragdoll/actions/runs/44085972714) 整体成功：TypeScript、Node 21 项通过/8 项跳过、Swift 41 项通过（50.844 秒），ZIP 解压后的签名/助手/SHA-256 校验和 artifact 上传通过。构建产物 14328654532 实际为 78,091,772 字节。
  - 本机 dist 应用已恢复为原证书签名版本并通过深度校验。未运行 Claude 测试、截图或 Apple 公证；分支验证按条件跳过发布步骤，未创建版本标签，正式标签发布尚未实测。
- **涉及文件**：`.github/workflows/release.yml`、`scripts/build.sh`、`runtime/test/migration.test.ts`、`README.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`87fcafa chore(release): build macOS app and publish tagged releases`、`695e547 fix(build): use system grep for Node checksum verification`、`d6b1dbc test(migration): gate local dsh restore behind integration flag`、`127cf11 fix(release): install Codex for real migration tests`、`b57b930 test(migration): isolate dsh attachment integration subtest`、`2aa2f07 fix(release): serialize Swift tests on hosted runners`，均已普通推送至 `origin/main`；本条由后续文档提交补记验证结果和实际哈希。

---

## [2026-11-17 21:04] README 项目首页与文档整理

- **需求/问题描述**：
  > 参照用户提供的 GitHub README 截图，改善项目介绍的排版与阅读体验。
- **实际实现的功能与改动**：
  - 添加 README 专用猫咪 SVG、居中标题、简介、平台/技术/构建徽章与导航，使用表格展示功能和支持来源。
  - 优先介绍功能、源码安装与首次使用；详细操作及开发/签名/测试/发布说明分别整理到使用指南和开发文档。
  - 修正年度热力图与可选预算说明；通过 GitHub API 确认暂无正式 Release，保留签名、隐私和未验证能力的限制。
  - SVG XML、9 个引用文件及 3 个章节目标、Git diff 格式检查通过；7 个外部入口与徽章均返回 HTTP 200。仅文档与标识资源变更，未执行应用测试、构建或截图/视觉检查。
- **涉及文件**：`README.md`、`docs/assets/ragdoll.svg`、`docs/USAGE.md`、`docs/DEVELOPMENT.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`be4d3eb docs(readme): present project features and getting started`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 21:13] 将猫咪标识设置为应用图标

- **需求/问题描述**：
  > 将 README 中的猫咪标识设置为 Ragdoll 应用图标。
- **实际实现的功能与改动**：
  - 复用现有 SVG，通过 AppKit 与 iconutil 生成标准多尺寸 `Ragdoll.icns`；设置 `CFBundleIconFile`，共享打包脚本复制图标到应用 Resources，本地和 CI 打包均使用该资源。
  - 10 个资源覆盖 16–1024 像素，透明圆角与 alpha 检查通过；8 项解包像素完全一致，16/32 像素传统资源仅半透明边缘颜色有系统转换差异，非透明主体一致。打包图标与源 ICNS 字节一致。
  - 实际 release 构建、有效 Apple Development 签名、深度签名和内置助手自检通过；Bash、plist 及 Git diff 检查通过，LaunchServices 注册新版元数据成功。
  - 未修改应用业务逻辑，未执行应用业务测试、Claude 测试或截图/视觉检查；Finder/Dock 实际显示未验证。
- **涉及文件**：`packaging/Ragdoll.icns`、`packaging/Info.plist`、`scripts/build.sh`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`0ed9a13 feat(macos): use Ragdoll cat as application icon`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-17 21:27] 系统提示词折叠与对话布局

- **需求/问题描述**：
  > 系统提示词默认折叠、点击展开，隐藏工具调用，对话界面参考用户提供的第三张图。
- **实际实现的功能与改动**：
  - system/developer 及独立注入上下文使用默认收起的系统提示词栏，展开保留完整可选择正文；包含实际用户请求的消息正常显示。
  - 对话界面隐藏工具消息及运行事件入口，过滤后按 100 条分页；原始消息、索引、搜索、归档和执行记录保留。
  - 用户消息改为右侧气泡和头像，助手使用左侧头像与无背景正文，时间靠近身份信息；输入框采用紧凑固定高度，保留附件、模型、发送和停止。
  - 新增 3 项分类/分页回归先因缺失展示入口编译失败，实现后通过；全部 44 项 Swift 测试通过（24.872 秒）。release 编译、临时签名预览构建、深度签名完整性和内置助手自检通过，Git diff 格式检查通过。
  - 开发证书签名返回 CSSMERR_TP_CERT_REVOKED；新版保存为 dist/Ragdoll.preview.app，原 dist/Ragdoll.app 已恢复，原可执行文件 SHA-256 不变且签名完整性校验通过。预览包不用于独立后台服务；未截图、验证实际点击或运行 Claude 测试。
- **涉及文件**：`Sources/Ragdoll/ConversationView.swift`、`Tests/RagdollTests/ConversationTests.swift`、`docs/USAGE.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`memory/gotchas.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`29f1352 fix(chat): fold system prompts and hide tool calls`，已普通推送至 `origin/main`，远端 SHA 与本地一致；本条由后续文档提交补记。

---

## [2026-11-17 21:38] 添加 system prompt 总折叠项

- **需求/问题描述**：
  > 在会话详情中为系统提示词再增加一个名为 system prompt 的总折叠项。
- **实际实现的功能与改动**：
  - 连续的系统提示词归入默认收起的 `system prompt`，展开后保留各条系统提示词的独立折叠与全文选择；用户和助手消息顺序保留。
  - 隐藏工具后先分组、再按 100 项分页，避免截断提示词组；原始消息与存储保留，历史会话和对话共用实现。
  - 新增两项分组/分页回归先因缺少分组入口编译失败；实现后全部 46 项 Swift 测试通过（21.670 秒），release 构建及 Git diff 检查通过。
  - 更新 `dist/Ragdoll.preview.app`，临时签名完整性和内置助手自检通过；原正式包可执行文件 SHA-256 不变且签名完整性通过。预览包不用于独立后台服务；未验证实际点击或视觉效果，未执行 Claude 测试。
- **涉及文件**：`Sources/Ragdoll/ConversationView.swift`、`Tests/RagdollTests/ConversationTests.swift`、`docs/USAGE.md`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`c40424f feat(chat): group system prompts under a parent disclosure`，已普通推送至 `origin/main`，远端 SHA 与本地一致；本条由后续文档提交补记。

---

## [2026-11-17 21:52] 核查台前调度图标并刷新应用登记

- **需求/问题描述**：
  > 台前调度中显示默认图标，没有显示 Ragdoll 猫咪图标。
- **实际实现的功能与改动**：
  - 核查当前预览包的 Info.plist、ICNS 和 LaunchServices 登记，均已包含猫咪图标；系统返回的运行中应用图标与资源一致。
  - 隔离 AppKit 应用正常启动后返回 256 像素快照，在相同尺寸下与包内图标摘要一致；未发现需要修改应用代码的图标加载缺陷。
  - 刷新预览包登记并正常重启，新进程完成启动且图标数据与资源一致；清理隔离复现应用及其登记。
  - 最终源码全部 46 项 Swift 测试通过（20.269 秒），正式包与预览包深度签名完整性通过，Git diff 格式检查通过。未重新打包、运行 Claude 测试或截图；台前调度实际显示是否恢复尚未确认。
- **涉及文件**：`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`memory/gotchas.md`、`docs/CHANGELOG.md`。
- **Git 提交**：`efdd80e docs(macos): record Stage Manager icon diagnostics`，已普通推送至 origin/main，远端 SHA 与本地一致；本条由后续文档提交补记。

---

## [2026-11-17 22:04] 按会话来源显示助手品牌头像

- **需求/问题描述**：
  > 助手头像显示对应的 Codex、Claude 或 DeepSeek 图标，并自行查找图标资源。
- **实际实现的功能与改动**：
  - 原生 Codex、Claude Code、Claude 聊天导入及 DeepSeek Harness 使用对应品牌头像；带 nativeSource 的 ACP 复用原生品牌，未知来源保留通用头像。
  - Lobe Icons 三张 PNG 与 MIT 许可随应用本地打包；Codex 模板随文字颜色变化，Claude/DeepSeek 保留品牌色。应用优先读取 Contents/Resources 中的资源 Bundle，开发运行使用 SwiftPM Bundle。
  - 来源映射回归先因缺少实现编译失败；最终全部 48 项 Swift 测试通过（21.379 秒），release 构建及 Git diff 检查通过，包内三张图标与源文件逐字节一致。
  - 更新并重启 `dist/Ragdoll.preview.app`，临时签名完整性和内置助手自检通过；原正式包 SHA-256 不变且签名完整性通过。未截图或验证实际窗口显示，未运行 Claude 接入测试；预览包不用于独立后台服务。
- **涉及文件**：`Package.swift`、`Sources/Ragdoll/ConversationView.swift`、`Sources/Ragdoll/Resources/AssistantIcons/`、`Tests/RagdollTests/ConversationTests.swift`、`memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。
- **Git 提交**：用户于 2026-11-20 调整产品范围并移除对话，头像改动随视图移除；未提交原件保存在本机 `.agent/checkpoints/token-only/`。

---

## [2026-11-18 11:08] 改版对话工作区

- **需求/问题描述**：
  > 参考 Cherry Studio 的对话界面，左侧采用 Codex 的项目与子对话结构。
- **实际实现的功能与改动**：
  - 对话页使用紧凑导航，按完整工作目录组织对话。项目可折叠，搜索时展开命中项目，项目加号打开预填路径的新建表单。
  - 聊天区使用紧凑标题、居中消息列、原生主题色和独立输入框，保留迁移、恢复、附件、Agent 选项、发送与停止。历史会话保留平铺列表。
  - 49 项 Swift 测试、release 构建、临时签名及助手自检通过。使用隔离预览验证项目展开折叠、打开子会话、搜索空结果、清除搜索、首次打开新建表单预填完整工作目录，以及切换至历史会话。未截图或调用原生 Agent 发送消息。
- **涉及文件**：`Sources/Ragdoll/RootView.swift`、`Sources/Ragdoll/ConversationView.swift`、`Sources/Ragdoll/ConversationProjectList.swift`、`Tests/RagdollTests/ConversationProjectTests.swift`、`docs/USAGE.md`、`docs/CHANGELOG.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`。
- **Git 提交**：`6bbd748 feat(chat): organize conversations by project`、`7a576f8 fix(chat): prefill the selected project on first open`。

---

## [2026-11-18 12:04] 输入框模型与推理强度选择

- **需求/问题描述**
  > 在会话输入框右下角提供模型与推理强度选择。
- **实际实现的功能与改动**
  - 历史会话和对话的 Codex 输入框提供原生模型弹层。打开时按会话的 Agent、工作目录和 Codex home 读取实际清单。
  - 各会话保留独立选择。切换模型后清除原强度覆写，按新模型提供的档位显示。发送时把模型和强度传入 Codex，选择默认时恢复会话默认值。
  - 50 项 Swift 测试、22 项 Node 测试、TypeScript 检查、release 构建、预览签名和助手自检通过。隔离预览验证了历史会话恢复前选择模型、推理强度和默认项。未发送生成请求或截图。
- **涉及文件** `Sources/Ragdoll/AgentOptionsView.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/ConversationView.swift`、`Tests/RagdollTests/ComposerTests.swift`、`runtime/src/agents.ts`、`runtime/src/main.ts`、`runtime/test/integration.test.ts`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交** `0b52738 feat(chat): add Codex model and reasoning picker`，已推送至 `origin/main`。

---

## [2026-11-18 21:14] ACP 会话自动读取可用模型

- **需求/问题描述**
  > 模型选择器自动读取 ACP 可调用的模型。
- **实际实现的功能与改动**
  - ACP 历史会话打开模型选择器时自动连接原 Agent。新建、恢复和配置更新均读取当前会话声明的配置。
  - 模型弹层支持分组模型、旧版清单和模型相关配置。选择发送给当前 ACP 会话，界面使用 Agent 确认的配置更新。
  - 51 项 Swift 测试、23 项 Node 测试、TypeScript 检查、发布构建、预览签名和助手自检通过。隔离预览以真实 DeepSeek ACP 会话验证模型加载与推理强度更新。
- **涉及文件** `Sources/Ragdoll/AgentOptionsView.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/ConversationView.swift`、`Tests/RagdollTests/ComposerTests.swift`、`runtime/src/agents.ts`、`runtime/src/main.ts`、`runtime/test/integration.test.ts`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交** `a1bdcd1 feat(acp): discover models from active sessions`，已推送至 `origin/main`。

---

## [2026-11-19 09:48] 修复原生 Codex 模型目录

- **需求/问题描述**
  > 模型选择器应自动读取当前 Codex 的可用模型。
- **实际实现的功能与改动**
  - 默认 Codex Agent 优先使用 ChatGPT 桌面版随附的 Codex，模型查询、会话新建与恢复、迁移共用同一个进程入口。保留显式命令和 PATH 配置。
  - 真实 app-server 回归先失败后通过。预览包的内置运行时查询到 10 个模型，包含 `gpt-6.2-sol`，并验证显式配置。51 项 Swift 测试、21 项常规 Node 测试、1 项真实 Codex 回归、TypeScript 检查、发布编译及临时签名预览自检通过。按证书名称选取的签名身份被系统判定已撤销。
- **涉及文件** `runtime/src/rpc.ts`、`runtime/src/agents.ts`、`runtime/src/migration.ts`、`runtime/test/integration.test.ts`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交** `12cff7f fix(codex): use desktop model catalog`，已推送至 `origin/main`。

---

## [2026-11-19 09:57] 只保留一份 Ragdoll 应用包

- **需求/问题描述**
  > 本机只保留一份编译好的 Ragdoll 应用包。
- **实际实现的功能与改动**
  - 本地脚本完成签名和自检后更新 `dist/Ragdoll.app`，旧包仅在替换过程中用于恢复。历史应用包、验证副本及旧发布压缩包已移到废纸篓。
  - 旧脚本实测留下历史包，新脚本实测签名失败时保留原包，重建成功后仍只保留一个应用包。按原包证书指纹签名，深度校验、自检和包内查询 10 个 Codex 模型均通过。
- **涉及文件** `scripts/build.sh`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交** `2894181 fix(build): keep a single app bundle`，已推送至 `origin/main`。

---

## [2026-11-19 17:55] 首页 DeepSeek V4.1 Flash 高峰价估算

- **需求/问题描述**
  > 点击首页第二张卡片，按 DeepSeek V4.1 Flash 高峰价查看已记录 Token 的估价。
- **实际实现的功能与改动**
  - 估价覆盖当前项目和来源筛选下的全部已记录用量，按缓存命中输入、未命中输入和输出分类计算人民币金额。 [DeepSeek 官方价目](https://api-docs.deepseek.com/zh-cn/quick_start/pricing/)
  - 新增回归先因缺少估价属性编译失败，接入估价后 52 项 Swift 测试通过。发布构建、深度签名、包内自检及隔离启动通过。窗口点击和视觉尚未实测。
- **涉及文件** `Sources/Ragdoll/DashboardView.swift`、`Sources/RagdollCore/Analytics.swift`、`Tests/RagdollCoreTests/AnalyticsTests.swift`、`docs/USAGE.md`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交** `bc621f1 feat(dashboard): estimate token costs at DeepSeek peak rates`，已推送至 `origin/main`。

---

## [2026-11-19 18:03] 首页 DeepSeek 估价切换峰谷价

- **需求/问题描述**
  > 首页 DeepSeek 卡片默认按峰价显示，点击切到谷价，两档均按总 Token 用量计算。
- **实际实现的功能与改动**
  - 卡片显示人民币金额和当前档位，点击切换峰价与谷价。谷价是同一份总 Token 用量折算的峰价金额的一半。 [DeepSeek 官方价目](https://api-docs.deepseek.com/zh-cn/quick_start/pricing/)
  - 52 项 Swift 测试通过，回归覆盖两档金额和空用量。发布构建、深度签名、包内自检及隔离启动通过。尚未实测窗口点击或视觉效果。
- **涉及文件** `Sources/Ragdoll/DashboardView.swift`、`Sources/RagdollCore/Analytics.swift`、`Tests/RagdollCoreTests/AnalyticsTests.swift`、`docs/USAGE.md`、`memory/`、`docs/CHANGELOG.md`。
- **Git 提交** `c1d91f9 fix(dashboard): toggle DeepSeek peak and off-peak estimates`，已推送至 `origin/main`。

---

## [2026-11-19 19:54] 自动更新归档仓库 README

- **需求/问题描述**
  > 自动在 Git 归档仓库的 `README.md` 展示首页活动信息，省去 DeepSeek 对比估价。
- **实际实现的功能与改动**
  - 前台和后台归档都更新根目录 README 中的活动区块及热力图，显示美元估算成本、Token、会话总数、项目活动和可打开归档文本的最近会话。统计沿用当前价格和项目排除设置。
  - 已有 README 的正文按原样保留，生成区块随归档提交并使用既有推送配置。暂存和未提交的人工修改受到保护。
  - 回归先因缺少 README 失败，完整 Swift 测试 54 项通过。发布构建、Apple Development 签名校验与包内运行时自检通过。签名包内独立服务在隔离环境读取一条 Codex 测试会话，生成 README 与热力图并推送至本地裸仓库，远端与本地提交一致。
- **涉及文件** `Sources/RagdollCore/Archive.swift`、`Sources/RagdollCore/ArchiveActivity.swift`、`Sources/RagdollCore/BackgroundService.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/SettingsView.swift`、`Tests/RagdollCoreTests/`、`docs/USAGE.md`、`docs/CHANGELOG.md`、`memory/`。
- **Git 提交** `51cb005 feat(archive): publish activity in repository README`，已推送至 `origin/main`。

---

## [2026-11-19 20:25] 将活动报告放入本地归档仓库

- **需求/问题描述**
  > 将已生成的报告放到本地 Git 归档文件夹。
- **实际实现的功能与改动**
  - 把从已提交的会话元数据生成的 README 和热力图复制到配置的本地归档仓库根目录。
  - 目标文件与原始生成文件逐字节一致，SVG 解析通过。Git 确认两份文件均未跟踪。
- **涉及文件** 本地归档仓库的 `README.md` 和 `ragdoll-token-activity.svg`。
- **Git 提交** 报告按用户指定的本地范围交付，两份文件保存在工作区。

---

## [2026-11-19 20:46] 发布归档仓库活动报告

- **需求/问题描述**
  > 按用户确认，将活动报告推送到公开归档仓库的 `main` 分支。
- **实际实现的功能与改动**
  - 校验本地报告、热力图、清单摘要及最近会话链接，仅提交这三份文件并执行普通推送。
  - 远端分支指向发布提交。GitHub 可以读取 README 和 SVG，仓库首页包含活动概览与热力图引用。
- **涉及文件** 归档仓库的 `README.md`、`ragdoll-token-activity.svg` 和 `.ragdoll-activity.json`。
- **Git 提交** `ef4bfcb docs(archive): publish activity README`，已推送到归档仓库 `main`。

---

## [2026-11-20 10:04] 仅保留每个会话的 Token 用量

- **需求/问题描述**：
  > 去掉对话功能，只保留每个会话的 Token 用量数据。
- **实际实现的功能与改动**：
  - 移除对话、续聊、迁移、ACP、聊天导入及其四项运行依赖；界面保留首页、会话用量明细和设置，支持会话名称/项目/ID 搜索及来源/项目/日期筛选。
  - 会话只保存身份、名称、来源、项目、时间、模型和输入/输出/缓存 Token 明细；保留热力图、成本预算、请求去重、后台扫描和 Git 用量备份。
  - 旧 SQLite 先建立恢复副本，事务中删除正文、全文搜索和重复摘要，再回收空间；新归档只生成用量 JSON 与活动报告，旧 Git 历史和源日志保留。
  - 回归先失败，实施后 Swift 44 项、允许的 Node 10 项及 TypeScript 检查通过。真实旧库隔离迁移的 861 个会话逐条一致，1,786,507,264 → 4,554,752 字节。
  - release 构建、原有效 Apple Development 身份签名与深度校验、包内 usage-only 自检通过。正式应用已启动，原有 861 个会话和 21,767 条用量完整保留；扫描后 863 个会话，索引约 4.37 MiB。恢复副本约 1.03 GiB，旧归档仍占用原有空间。
  - 未进行截图、视觉或窗口交互验证，未运行 Claude 测试。工作区已有头像改动原件保存在忽略目录 `.agent/checkpoints/token-only/`。
- **涉及文件**：`Sources/Ragdoll/`、`Sources/RagdollCore/`、`Tests/`、`runtime/src/`、`runtime/test/`、`runtime/package.json`、`runtime/package-lock.json`、`.github/workflows/release.yml`、`README.md`、`docs/`、`memory/`。
- **Git 提交**：`e9760e6 refactor(usage): retain only per-session token data`，已普通推送至 `origin/main`。

---

## [2026-11-22 09:55] 集成 Codex 5h 窗口手动激活

- **需求/问题描述**：
  > 研究 Codex Tools 的“激活 5h 窗口”，并集成到 Ragdoll。
- **实际实现的功能与改动**：
  - 设置的数据来源为每个 Codex 目录提供激活按钮，使用对应文件式 ChatGPT 登录；先查额度，再按需发送固定 hello，完成后重新查询。
  - 区分已激活、已有活动窗口、额度耗尽和请求完成但尚未确认；加入并发保护、超时、响应上限、重定向拒绝和错误脱敏。不创建本地对话或持久保存凭据。
  - 使用 eventsource-parser 解析 SSE；runtime 与 AppModel 回归先失败，随后 TypeScript、允许的 Node 13 项及 Swift 套件 45 项通过。真实旧库检查跳过，未运行 Claude 测试。
  - 真实账号及包内 NDJSON 调用均返回 alreadyActive，未发送额外推理；同证书 release 构建、深度签名、包内自检和许可检查通过，已正常重启正式应用。
  - 当前账号窗口已经活动，尚未实测从未激活到激活；未进行截图或窗口交互验证。过期凭据需要通过 Codex 重新登录，上游私有接口及模型变化可能影响功能。
- **涉及文件**：`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/SettingsView.swift`、`Tests/RagdollTests/StartupTests.swift`、`runtime/src/codex-warmup.ts`、`runtime/src/main.ts`、`runtime/test/codex-warmup.test.ts`、`runtime/package.json`、`runtime/package-lock.json`、`docs/USAGE.md`、`docs/THIRD_PARTY.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md` 和 `memory/`。
- **Git 提交**：`8b82aae feat(codex): add manual five-hour window activation`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-22 10:15] 侧栏 Codex 多账号管理

- **需求/问题描述**：
  > 在侧栏提供独立入口，像参考图一样显示两个账号，支持切换并分别激活 5h 窗口。
- **实际实现的功能与改动**：
  - 新增原生“Codex 账号”页，显示邮箱、套餐、当前登录、5h/周额度、重置时间和选中账号详情，提供刷新、切换及各账号独立激活。
  - 复用本机 Codex Tools 2.10.0 的账号库和 CLI，自动刷新对应登录；账号摘要采用字段白名单，凭据不进入 Swift、SQLite 或归档。切换更新本机登录文件，现有 Codex/CLI 进程需要重新打开。
  - 两个真实账号的独立激活分别返回 requestSent 和 alreadyActive，当前登录保持不变；真实 hello 请求收到 completed，但新窗口尚未获额度查询确认。兼容缺少 Content-Type 的合法 SSE，保留失败、截断和响应上限保护。
  - runtime 与 AppModel 回归先失败；最终 TypeScript、允许的 Node 16 项、Swift 套件 47 项及单独真实 AppModel 检查通过。隔离 HOME 的真实副本来回切换通过，真实 auth.json 未变化，副本已删除。
  - 同证书 release 构建、深度签名、包内自检与包内账号读取/刷新通过，已正常启动新版应用。未进行视觉验证、客户端重启后身份验证或 Claude 测试；真实旧库迁移检查跳过。
- **涉及文件**：`Sources/Ragdoll/CodexAccountsView.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/RootView.swift`、`Sources/Ragdoll/SettingsView.swift`、`Tests/RagdollTests/StartupTests.swift`、`runtime/src/codex-accounts.ts`、`runtime/src/codex-warmup.ts`、`runtime/src/main.ts`、`runtime/test/codex-accounts.test.ts`、`runtime/test/codex-warmup.test.ts`、`README.md`、`docs/` 和 `memory/`。
- **Git 提交**：`38f1efb feat(codex): add multi-account sidebar management`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-22 10:40] 窗口刷新后自动激活 Codex

- **需求/问题描述**：
  > 参考激活 5h 功能，等待 5h 窗口刷新后自动发送消息。
- **实际实现的功能与改动**：
  - 各账号新增默认关闭的自动激活开关，持久保存等待时间和结果；按服务端 resetAt 加 30 秒缓冲刷新额度、按需发送固定 hello，不切换当前登录。
  - GUI 和已有后台服务复用共享调度器及 ServiceLease，手动账号操作使用同一操作锁；发送前持久登记尝试，Node 在 HTTP 发送前再次核对开关和标记，用户后续开关操作不会被旧结果覆盖。
  - 已确认窗口按实际重置时间等待；未确认请求至少等待 5h，推理失败或中断后暂停。免费查询失败延迟重查，已有活动窗口、5h/周额度耗尽时跳过；账号页手动结果更新自动等待状态。
  - 共享账号摘要模型移入 RagdollCore；状态文件不含凭据或消息正文，不进入用量归档，不增加依赖或系统定时任务。退出后继续需启用独立后台服务，休眠恢复后检查。
  - 回归先失败后通过；最终 TypeScript、允许的 Node 17 项和 Swift 套件 57 项通过，显式真实自动调度检查单独通过。两个真实账号仅登记未来窗口，重复检查和独立后台进程均未发送推理。
  - 同证书签名打包、深度签名、包内自检、包内取消保护与独立后台等待登记通过，已正常启动新版应用。未实测跨越完整 5h、休眠恢复或视觉效果；未运行 Claude 测试，真实自动开关保持默认关闭。
- **涉及文件**：`Sources/RagdollCore/CodexAccount.swift`、`Sources/RagdollCore/CodexAutoActivation.swift`、`Sources/RagdollCore/BackgroundService.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/CodexAccountsView.swift`、`Tests/RagdollCoreTests/CodexAutoActivationTests.swift`、`Tests/RagdollTests/StartupTests.swift`、`runtime/src/`、`runtime/test/`、`README.md`、`docs/` 和 `memory/`。
- **Git 提交**：`0ec3ce9 feat(codex): activate windows automatically after reset`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-22 11:26] 切换账号后自动重新打开 ChatGPT

- **需求/问题描述**：
  > 点击切换后桌面端没有变化，设置切换后自动重新打开。
- **实际实现的功能与改动**：
  - 账号切换确认成功后，正常退出并重新打开 ChatGPT（com.openai.codex）；等待旧进程退出后再启动，保留账号操作锁，不使用强制终止或 AppleScript 自动化权限。
  - 历史同步警告时先显示警告；退出被阻止、15 秒未退出或启动失败时明确显示登录已切换及手动处理提示，保留已返回的账号列表。更新账号页与使用文案，独立 CLI 仍需手动重开。
  - 生命周期回归先缺少实现失败，独立真实 AppKit 应用的首次启动、旧 PID 退出、新 PID 和拒绝退出两项检查通过（19.881 秒）。Swift 全套通过（报告 59 项、15.708 秒，4 项条件检查跳过）；TypeScript、允许的 Node 17 项通过（3 项真实请求跳过）。
  - 同证书 release 打包、深度签名和包内自检通过，已正常启动新版 Ragdoll（PID 29331）。当前 ChatGPT PID 19563 保持不变，无残留测试应用。
  - 未切换真实账号或重启当前对话客户端，未验证真实客户端重开后的身份或视觉效果，未运行 Claude 测试。自动重新打开会中断桌面端运行中的任务。
- **涉及文件**：`Sources/Ragdoll/CodexDesktop.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/CodexAccountsView.swift`、`Tests/RagdollTests/CodexDesktopTests.swift`、`runtime/src/codex-accounts.ts`、`docs/USAGE.md`、`docs/DEVELOPMENT.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md` 和 `memory/`。
- **Git 提交**：`e94c8b7 fix(codex): reopen desktop after account switch`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-22 12:18] 额度刷新后向桌面端原会话发送一次消息

- **需求/问题描述**：
  > 在 Codex 账号页选择某项目的某个会话，输入自己的消息，只在下一次额度刷新后发送一次，由桌面端原会话继续执行。
- **实际实现的功能与改动**：
  - 各账号卡片新增项目、会话、多行消息与设置/取消入口；候选会话不受用量页搜索影响，计划显示目标、检查时间和最近结果。
  - 前后台复用账号锁并持久记录单次计划，等待启用时的 5h 重置时间加 30 秒缓冲，刷新额度后发送。账号变化或不明结果暂停，额度耗尽等待恢复；发送前复核最新授权，确认入队后关闭计划。
  - 使用桌面内置 Codex 的原生持久队列和指定会话唤醒深链接；辅助进程不恢复会话或运行模型步骤，不直接写桌面数据库。保留原会话模型、权限与原生队列处理，消息正文仅保存在私有本地计划中，不进入用量归档。
  - 新回归先失败后通过；Swift 套件报告 64 项通过（15.627 秒，4 项条件检查跳过），TypeScript 和允许 Node 19 项通过（3 项真实推理/账号请求检查跳过）。隔离真实原生队列验证持久化、重连、取消、去重、原样消息和目标校验；只读真实桌面会话检查通过，登录未变化。
  - 同证书 release 打包、深度签名、包内自检与三项队列/取消/路由检查通过，包内 NDJSON 拒绝缺少授权的计划。已正常启动新版 Ragdoll（PID 37425），当前 ChatGPT 保持 PID 19563。
  - 未向真实会话发送任意测试消息，未实测跨越完整 5h 后的桌面队列消费和模型执行、休眠恢复或视觉效果，未运行 Claude 测试；依赖桌面端当前原生队列协议及唤醒深链接。
- **涉及文件**：`Sources/Ragdoll/CodexMessageScheduleView.swift`、`Sources/Ragdoll/CodexAccountsView.swift`、`Sources/Ragdoll/AppModel.swift`、`Sources/RagdollCore/CodexScheduledMessage.swift`、`Sources/RagdollCore/BackgroundService.swift`、`Tests/RagdollCoreTests/CodexScheduledMessageTests.swift`、`Tests/RagdollTests/StartupTests.swift`、`runtime/src/codex-desktop.ts`、`runtime/src/codex-accounts.ts`、`runtime/src/main.ts`、`runtime/test/`、`docs/USAGE.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md` 和 `memory/`。
- **Git 提交**：`57ade53 feat(codex): schedule one-time desktop session messages`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-22 12:26] 消息计划优先显示最近项目

- **需求/问题描述**：
  > 在定时消息的项目选择列表中优先选择最近使用的项目。
- **实际实现的功能与改动**：
  - 项目列表复用候选会话的更新时间倒序，按首次出现顺序去重；最近使用的项目排在前面，会话更新后随重载调整。保留当前项目选择和已保存计划。
  - 使用真实 Store 与 AppModel 的回归先缺少属性失败后通过，覆盖最近项目优先、重复项目去重和更新后重排。Swift 全套报告 65 项通过（14.873 秒，4 项条件检查跳过）；未新增截图或运行 Claude 测试。
  - 同证书 release、深度签名和包内自检通过，已正常启动新版 Ragdoll（PID 39325），ChatGPT 保持原 PID 19563。
- **涉及文件**：`Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/CodexMessageScheduleView.swift`、`Tests/RagdollTests/StartupTests.swift`、`docs/USAGE.md`、`docs/CHANGELOG.md` 和 `memory/`。
- **Git 提交**：`611a724 fix(codex): prioritize recently used projects`，已普通推送至 `origin/main`；本条由后续文档提交补记。

---

## [2026-11-24 22:04] 支持识别 Antigravity 会话

- **需求/问题描述**：
  > 再支持识别 Antigravity 的会话。

- **实际实现的功能与改动**：
  - 新增 `antigravity` 来源（显示名 `Antigravity`），默认扫描 `ANTIGRAVITY_HOME` 或 `~/.gemini` 下的 `antigravity`、`antigravity-insiders`、`antigravity-cli` 及直接指定的数据目录；解析 `conversations/<id>.db`、`conversation_summaries.db` 与 `transcript_full.jsonl`，提取会话标题、工作区目录、父会话 ID、模型标识（规范化 `gemini-*-[a-z]` 部署后缀）及输入/输出/缓存读取/缓存写入明细，按响应 ID 与步骤序号去重，输出不含正文与附件字段。
  - 使用 Node 26 标准库 `node:sqlite` 只读访问数据库：无非空 `-wal` 时以 `immutable=1` 直接读取，不向源目录创建 `-shm` 或 `-wal`；存在非空 `-wal` 时复制到应用私有快照目录重放读取后立即删除，不读写 `/tmp`。过滤无本地会话文件的跨目录同步孤立摘要行。
  - `Settings.applyDefaultLocations` 为空白配置或旧版默认三来源配置（`codex`、`claude`、`dsh`）自动补充 `antigravity` 并记录已知来源，保留单来源隔离测试与用户自定义配置；首页来源筛选、名称映射、用量备份与文档同步更新。
  - Node 与 Swift 回归先在未实现时确认失败，实现后 TypeScript 严格检查通过，允许的 Node 测试 23 项通过（3 项跳过），Swift 全套测试报告 66 项通过（16.694 秒，4 项条件检查跳过）；本机 `~/.gemini` 只读扫描识别 2 个桌面端会话、过滤 `antigravity-cli` 跨目录孤立摘要，二次增量扫描产出 0 条。原证书 `CF68834CC55B59DD7A5E73B12EBD2B15F5A8FEAC` 签名打包、深度签名校验与包内 NDJSON 扫描通过；未运行 Claude 接入测试，未新增截图。

- **涉及文件**：
  - `runtime/src/antigravity.ts` (+693 / -0)
  - `runtime/src/logs.ts` (+9 / -4)
  - `runtime/src/main.ts` (+1 / -1)
  - `runtime/src/types.ts` (+5 / -2)
  - `runtime/test/antigravity.test.ts` (+311 / -0)
  - `Sources/RagdollCore/Models.swift` (+18 / -0)
  - `Sources/RagdollCore/BackgroundService.swift` (+11 / -7)
  - `Sources/Ragdoll/AppModel.swift` (+1 / -1)
  - `Sources/Ragdoll/RootView.swift` (+1 / -1)
  - `Sources/Ragdoll/DashboardView.swift` (+1 / -1)
  - `Tests/RagdollTests/StartupTests.swift` (+28 / -0)
  - `README.md` (+2 / -1)、`docs/USAGE.md` (+1 / -1)、`docs/VALIDATION.md` (+8 / -0)、`docs/CHANGELOG.md`、`memory/`

- **Git 提交**：待提交

---

## [2026-11-26 11:39] 清理会话归档历史与 SQLite

- **需求/问题描述**：
  > 会话归档仓库只保留 Token 用量信息，删除其他内容和相关旧历史，同时清理 SQLite。
- **实际实现的功能与改动**：
  - 从当前版本和全部保留历史中移除 `sessions/` 与旧清单 `.ragdoll-manifest.json`，清除 `archive-before-publish` 引用；保留会话身份、来源、项目、时间、模型、Token 明细、当前清单及用量报告。用户明确授权后使用精确远端 SHA lease 更新 `origin/main` 并替换原本地目录。
  - 最终同步至 1015 个用量会话，清理前后用量文件及报告逐字节一致，旧 861 个会话四类 Token 无减少。真实旧副本检查先失败，清理后的文件/schema/历史检查与 `git fsck --full` 通过；调用实际 `Archive.restore` 写入独立 SQLite 后逐条 Session 比较通过。
  - 仓库从约 4.3 GB 缩至约 11 MB；恢复原进程后，实际自动归档提交 `780f944` 已普通推送。远端重新克隆约 11 MB、Git 约 2.7 MB，完整历史、1015 个会话恢复与 Token 汇总再次验证通过。
  - SQLite 主库使用标准 backup 建立恢复点，执行 secure_delete/VACUUM 后由 5,419,008 缩至 5,341,184 字节；1015 个会话和 1 条设置的全部行摘要不变，integrity_check 通过、空闲页为零。旧 `index.sqlite.before-usage` 1,106,419,712 字节经摘要核对后移出应用目录，空 conversations 目录已删除。
  - 最终 Git 恢复 bundle 1,989,846,363 字节包含全部 4 个旧引用并通过 verify，SQLite 当前库备份与旧恢复副本保存在已忽略的私有 `.agent/token-only-cleanup/`，未上传。未修改原始工具日志或应用源码行为，未运行 Claude 测试或截图。
- **涉及文件**：归档仓库的 `sessions/`、`.ragdoll-manifest.json` 与 Git 历史，应用数据目录的 `index.sqlite`、旧迁移副本及空目录；本仓库的 `memory/agents.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`、`docs/CHANGELOG.md`。恢复点、操作脚本和验证文件保存在已忽略目录，不提交会话数据。
- **Git 提交**：归档 `33c05ae351ccad0215d578e5ee6cd83664824e77 chore(archive): retain only session token usage` 已推送；源码记录 `0b1481ed258c01bdf8fe9b999517d33499a65297 docs(archive): record token-only storage cleanup` 已普通推送至 `origin/main`，本条由后续文档提交补记。

---

## [2026-11-27 18:30] 用量归档改为手动提交与推送

- **需求/问题描述**：
  > 用量归档仓库每天提交次数过多，改为自动写入文件，由用户手动触发 commit 和 push。
- **实际实现的功能与改动**：
  - 默认归档只写会话 Token JSON、清单、README 活动报告与热力图，不暂存、不提交、不推送；自动写入继续保留 30 秒防抖与最长 5 分钟合并，未提交文件仍可在重启后恢复。
  - 设置页与文件菜单增加“提交并推送”，先保存最新数据，再仅提交应用管理的文件并普通推送；未设置远端时显示“提交用量”，只创建本地提交。保存远端配置不触发发布，无变化时沿用已有提交。
  - 移除前后台自动推送及自动重试；后台手动请求绑定当时的归档目录与远端，只消费一次，旧 pending 和旧请求文件不触发发布。失败保留本地提交，由用户再次手动重试；外部暂存、人工编辑和目录锁保护保留。
  - 新回归先确认旧行为失败；Swift 全套报告 70 项通过（13.732 秒，4 项条件检查跳过），最终前后台 3 项复核通过（3.371 秒）；TypeScript、runtime 构建及允许 Node 23 项通过（3 项跳过）。真实本地 Git 远端覆盖首次与累积提交、无变化、推送失败后重启不重试及手动重试。
  - 原证书签名 release、深度校验与包内 usage-only 自检通过，已更新并启动 `dist/Ragdoll.app`。真实用量文件已自动更新，HEAD 保持 `788a162`、提交数 492、暂存区为空；没有为验证提交或推送真实用量。未运行 Claude 接入测试，未截图。
- **涉及文件**：
  - `Sources/RagdollCore/Archive.swift`、`ArchiveSync.swift`、`BackgroundService.swift`
  - `Sources/Ragdoll/AppModel.swift`、`SettingsView.swift`、`RagdollApp.swift`
  - `Tests/RagdollCoreTests/StoreArchiveTests.swift`、`ArchiveSyncTests.swift`、`BackgroundServiceTests.swift`、`UsageOnlyTests.swift`、`Tests/RagdollTests/ManualArchiveTests.swift`
  - `README.md`、`docs/USAGE.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md`、`memory/`
- **Git 提交**：源码 `ae1251c90538c905077f0976a7f83202ac3b227e feat(archive): publish usage only on manual request` 已普通推送至 `origin/main`，实际哈希由本次文档提交补记。用量归档未提交或推送。

---

## [2026-11-27 18:35] 首页工具栏添加用量提交按钮

- **需求/问题描述**：
  > 将手动提交和推送按钮放到首页右上角、刷新按钮左侧。
- **实际实现的功能与改动**：
  - 首页工具栏复用手动归档操作。配置远端时显示“提交并推送”，未配置时显示“提交用量”。设置页和文件菜单也提供该操作。
  - 三项前后台归档回归通过。原证书签名、深度校验和包内自检通过。重启后通过 macOS 无障碍属性确认工具栏按钮顺序，真实归档 HEAD 保持不变。
- **涉及文件**：`Sources/Ragdoll/RootView.swift`、`README.md`、`docs/USAGE.md`、`docs/CHANGELOG.md`、`memory/`。
- **Git 提交**：`b41890c1502de673ecfb8ce3aef88e1c593d4fd4 feat(archive): add publish button to home toolbar`，已推送源码 `origin/main`。

---

## [2026-12-02 18:55] 修复首页未定价用量

- **需求/问题描述**：
  > 修复首页估算总成本漏算已有用量的问题。
- **实际实现的功能与改动**：
  - 补齐 12 项 USD 费率和 6 个模型别名。旧价格表升级时保留已配置费率，原始模型名称的自定义价格优先。零 Token 用量成本为零。
  - 使用当前公开费率估算，DeepSeek 采用峰价，ChatGPT 登录的 Codex 自动审批采用当前零费率。相同真实索引的已定价用量由 17,372/32,114 提升至 32,114/32,114，估算总成本由 US$586.57 更新为 US$805.40，Token 总量均为 4,273,506,185。
  - 两项回归先失败后通过。Swift 串行测试报告 72 项、4 项条件跳过、零失败。原证书签名构建、深度校验、包内自检和正式应用启动通过，正式价格表已升至 18 项。用量归档 HEAD 保持 `f4ed6e2`。
- **涉及文件**：
  - `Sources/RagdollCore/Analytics.swift` (+12 / -2)、`Models.swift` (+23 / -0)、`Store.swift` (+6 / -3)
  - `Tests/RagdollCoreTests/AnalyticsTests.swift` (+27 / -0)、`StoreArchiveTests.swift` (+22 / -0)
  - `docs/USAGE.md`、`docs/CHANGELOG.md`、`memory/`
- **Git 提交**：`e00d64557a68de949a6db00334217106509cda26 fix(pricing): cover unpriced model usage`，已推送源码 `origin/main`。

---

## [2026-12-02 19:05] 用量提交按钮高亮

- **需求/问题描述**：
  > 有用量归档待提交或本地提交待推送时，高亮“提交并推送”按钮。
- **实际实现的功能与改动**：
  - 首页和设置页使用同一发布状态，有待提交或待推送内容时使用系统强调样式。未配置远端时，“提交用量”按待提交状态高亮。
  - 检查归档工作区和实际推送分支，前后台归档及推送完成后刷新。真实 Git 回归先失败后通过，Swift 串行套件报告 73 项、4 项条件跳过、零失败。
  - 原证书签名构建、深度签名校验、包内自检及独立数据目录启动检查通过。
- **涉及文件**：
  - `Sources/Ragdoll/AppModel.swift`、`RootView.swift`、`SettingsView.swift`，`Sources/RagdollCore/Archive.swift`、`ArchiveSync.swift`
  - `Tests/RagdollCoreTests/ArchiveSyncTests.swift`、`Tests/RagdollTests/ManualArchiveTests.swift`、`docs/USAGE.md`、`docs/CHANGELOG.md`、`memory/`
- **Git 提交**：`63ace46b9bb959696cad0e4a3a3472e357a07b9e feat(archive): highlight pending publish action`，已推送源码 `origin/main`。

---

## [2026-12-02 22:36] 界面视觉与交互优化

- **需求/问题描述**：
  > 使用 frontend-design 方法优化 Ragdoll 原生 SwiftUI 界面。
- **实际实现的功能与改动**：
  - 新增 `DesignSystem.swift`：定义自适应浅/深色的 Ragdoll Sapphire 主色、三层冷调表面层级与四类 AI 来源识别色，绘制矢量 `RagdollMark` 猫咪标识替换侧栏通用图标，移除全大写英文眉标和千篇一律的卡片壳。
  - 重构 `RootView` 侧栏状态区与首次仓库引导卡片；重构 `DashboardView` 为统一指标账本带、带峰/谷价切换胶囊的可交互 DeepSeek V4.1 Flash 估价块、内嵌年份切换的全宽年度热力图面板、每周预算条以及带占比进度条与来源色标的项目活动和最近会话区，保留四档热力图绿色值、悬停浮层格式、自然日标签与工具栏提交高亮按钮。
  - 重构 `SessionUsageView` 为带清除按钮的搜索栏、来源色标列表、可复制路径与标识元信息区、四段式 Token 构成条（输入/输出/缓存读取/缓存写入）与四列对齐的用量记录列表。
  - 重构 `CodexAccountsView`、`CodexMessageScheduleView` 与 `SettingsView`：以紧凑汇总条和主从布局消除重复信息与纵向堆叠，为选中账号隔离定时消息表单状态，并以 macOS 分组表单与 860pt 阅读宽度整理设置页。
  - 新增 `TokenBreakdown` 与来源色标单元测试；Swift 串行测试报告 75 项通过（17.102 秒，4 项条件跳过，零失败）。原证书签名构建 `dist/Ragdoll.app`、深度签名校验、包内 usage-only 自检与独立数据目录启动检查通过（SQLite `quick_check` 返回 `ok`）。未运行 Claude 测试，未截图。
- **涉及文件**：
  - `Sources/Ragdoll/DesignSystem.swift`（新增）
  - `Sources/Ragdoll/RootView.swift`、`DashboardView.swift`、`SessionUsageView.swift`、`CodexAccountsView.swift`、`CodexMessageScheduleView.swift`、`SettingsView.swift`
  - `Tests/RagdollTests/DashboardTests.swift`、`docs/CHANGELOG.md`、`memory/`
- **Git 提交**：`a3dcfb26665e6a03f8eb174ff5d290429f16cdb8 feat(ui): redesign native SwiftUI interface and design system`，已推送源码 `origin/main`。

---

## [2026-12-02 23:00] 移除 Codex 账号页对 Codex Tools 的依赖

- **需求/问题描述**：
  > 这个不要依赖codex tools（截图显示 Codex 账号页提示“额度读取失败，请在 Codex Tools 中刷新或重新登录。”）

- **实际实现的功能与改动**：
  - [运行时独立多账号管理]：重写 `runtime/src/codex-accounts.ts`，完全移除 `/Applications/Codex Tools.app` CLI 与 `com.carry.codex-tools/accounts.json` 读取，改用 Ragdoll 私有数据目录 `<data-dir>/codex-accounts.json`（权限 `0600`、原子临时文件写入）管理账号；自动发现并同步 `$CODEX_HOME/auth.json` 的当前登录与轮换刷新令牌；直连 `https://chatgpt.com/backend-api/wham/usage` 读取 5h/周额度并在过期或 401/403 时通过 `https://auth.openai.com/oauth/token` 自动刷新并回写；内置标准 OpenAI OAuth PKCE 浏览器登录（`startLogin` / `waitLogin` / `cancelLogin`）支持新增账号与单账号重新登录；支持原生切换本机 `$CODEX_HOME/auth.json`、独立 5h 激活、定时消息发送与移除非当前账号；`runtime/src/main.ts` 透传 `--data-dir` 并在退出时关闭 OAuth 回调监听。
  - [原生 SwiftUI 账号页接入]：更新 `CodexAccount.swift`、`CodexScheduledMessage.swift`、`AppModel.swift` 与 `CodexAccountsView.swift`，新增“添加账号”、登录等待与“取消登录”横幅、单账号“重新登录”与“移除”按钮，移除全部 Codex Tools 提示与依赖。
  - [测试/验证]：TypeScript 严格检查、`npm --prefix runtime run build` 与允许的非 Claude Node 测试 27 项通过（1 项跳过，0 失败）；Swift 串行测试 75 项通过（18.578 秒，4 项条件跳过，0 失败）；原证书 `CF68834CC55B59DD7A5E73B12EBD2B15F5A8FEAC` 签名构建唯一 `dist/Ragdoll.app`，深度签名校验、包内自检与隔离包内 NDJSON 账号读取校验（`0600`、零凭据泄露）通过。未运行 Claude 测试，未实测真实浏览器 OAuth 交互或截图。

- **涉及文件**：
  - `runtime/src/codex-accounts.ts`、`runtime/src/codex-warmup.ts`、`runtime/src/main.ts`、`runtime/test/codex-accounts.test.ts`
  - `Sources/RagdollCore/CodexAccount.swift`、`Sources/RagdollCore/CodexScheduledMessage.swift`
  - `Sources/Ragdoll/AppModel.swift`、`Sources/Ragdoll/CodexAccountsView.swift`
  - `Tests/RagdollTests/StartupTests.swift`
  - `docs/USAGE.md`、`docs/THIRD_PARTY.md`、`docs/VALIDATION.md`、`docs/CHANGELOG.md`、`memory/plan.md`、`memory/progress.md`、`memory/verify.md`

- **Git 提交**：`69f3d4bf32770eddab477a111eb42ce188f5c19a feat(codex): manage multi-accounts natively without Codex Tools`，已普通推送至 `origin/main`。

---
