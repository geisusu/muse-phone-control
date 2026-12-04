# Mika 融合说明（v3，2026-12-04）

来源：开源安卓 AI 助手 Mika（github.com/wangzan101/Mika）的 README 与电脑端文档。
融合原则（li 定版，不破）：**代码级操控仍是主干**——Intent > adb > agent 优先；
Mika 的东西只作补强、降门槛、兜底，不把 GUI 点按升为主路径；
付款 / 验证码 / 滑块三条红线不变（见 SKILL.md 与 docs/security.md）。

## 借鉴点 → 融合方式 → 落点 → 优先级

| # | Mika 借鉴点 | 融合方式 | 落在仓库哪里 | 优先级 |
|---|---|---|---|---|
| 1 | 后台虚拟屏（VirtualDisplay）干活不占主屏，Android 14+ 焦点独立 | 只记为 B 层免 root 模式的远期可选执行面；A 层 root 方案主屏操控已够用，不引入虚拟屏运行时。B 层若落地，虚拟屏用来跑 UI 树兜底任务，避免抢主屏焦点 | docs/REQUIREMENTS.md（B 层能力子集）、docs/architecture.md（Optional layers） | 远期 |
| 2 | 免 root：无线调试配对一次即得 shell 级权限 | 新增「双层门槛」B 层：无线调试配对 → adb 通道（无 KSU 常驻、无 root runner、无本地 agent root 能力），只保留 adb 命令 + 已验证 Intent + UI 树读取定位子集；自愈/开机自启不保证（无线调试重启/Wi-Fi 切换会断，需用户重开） | docs/REQUIREMENTS.md（双层门槛）、SKILL.md（B 层前置检查）、docs/architecture.md（B 层图） | P0（文档先行，实现待排期） |
| 3 | 读屏梯队：无障碍树 > 内置 OCR > 视觉模型定位 | 操控梯队末端扩展：Intent > adb/agent > **UI 树读取定位** > OCR/视觉兜底。UI 树走 `uiautomator dump` 类只读抓取定位坐标再点按，属兜底执行，**每次使用必须在运行记录里标记「未验证路径」**；OCR/视觉只定位不决策，截图仍只作验证（见 SKILL.md） | SKILL.md（Operating rules 2）、docs/REQUIREMENTS.md（功能需求·操控梯队） | P0（梯队定版）；OCR/视觉实现 P1 |
| 4 | 悬浮胶囊「问当前屏」 | 降级为脚本形态：`scripts/host/` 方向新增「一键上下文抓取」——一次抓当前前台 App/Activity + UI 树摘要 + 截图，打包给 Agent 作上下文（对应差距清单条目）。不做悬浮窗 UI | docs/REQUIREMENTS.md（差距清单） | P1 |
| 5 | Ask / Autonomous 双模式（默认 Ask，只在花钱前问） | 直接采纳并写入 SKILL.md：默认 Ask（付款/验证码/方案选择三处停）；Autonomous 仅限用户显式开启、且不豁免三条红线与滑块禁令 | SKILL.md（Dual mode 一节） | P0（已定版） |
| 6 | 演示一次就把流程学成 skill | 半自动版：一次成功执行的运行记录（脱敏 JSON）可提炼为 playbook 草稿（入口 Intent、步骤序列、停顿点），人工审后才进 `examples/`/playbook 库；不做全自动自学习，避免把偶然路径固化成错误剧本 | docs/REQUIREMENTS.md（差距清单） | P1 |
| 7 | 内置 50+ App 使用知识库（含美团/淘宝/拼多多/抖音/微信等中国 App） | 不搬它的知识库；对应到本仓库已有机制：APK 静态提取 + 实发验证的 Intent 表（docs/INTENT_OPTIMIZATION.md）继续按 App 扩充。借鉴其「按 App 沉淀使用知识」的组织方式，playbook 与 Intent 表同目录归档 | docs/INTENT_OPTIMIZATION.md（已有机制，不改）、docs/REQUIREMENTS.md（差距清单·Intent 白名单扩充） | P1（持续） |
| 8 | 电脑端双入口：CLI+Skill 或 MCP Server 派任务 | 本仓库已有 Skill+脚本入口；新增 MCP Server 入口列入差距清单：把 doctor/状态/Intent/agent 动作包装为 MCP tools，鉴权沿用 agent token 与白名单，不新开端口暴露面 | docs/REQUIREMENTS.md（差距清单）、docs/architecture.md（MCP 入口位置） | P1 |
| 9 | 任务过程可回放 / 可导出脱敏运行记录 | 采纳导出部分：运行记录导出为脱敏 JSON（步骤、命令类别、结果、耗时、是否走未验证路径；不含 IP/密钥/序列号/屏幕原文），格式先在 REQUIREMENTS 定版；可回放（逐步重演）不做，见「不借鉴」 | docs/REQUIREMENTS.md（差距清单） | P1 |
| 10 | 一分钟兼容性自检向导 | 并入现有 `scripts/doctor.sh` 的扩展方向：A/B 两层分别体检（A：root/KSU/DSH/隧道/agent；B：Android 版本、无线调试是否可用、adb 配对状态），输出「能用哪层、缺哪项」的向导式报告。脚本逻辑本次不改，只定需求 | docs/REQUIREMENTS.md（差距清单）、SKILL.md（B 层前置检查） | P0（需求定版） |
| 11 | 定时自动化任务 | 不在本仓库实现调度器；定时由 Agent 侧（Muse 定时任务）触发本仓库脚本即可，仓库只保证单次执行可脚本化、无交互阻塞（Ask 模式停顿点除外） | 本文件（仅决策记录） | 远期（不立项） |

## 不借鉴的点及理由

- **GUI 点按为主路径**：与 li 定版冲突。GUI 慢、脆、不可验证，且拼多多等动态渲染页实测 UI 树常抓空（见 INTENT_OPTIMIZATION 实测教训）；只保留为梯队末端兜底，且须标记未验证。
- **手机端内置模型预设 / Mika 自带 Agent 本体**：本仓库定位是「Muse 的手机执行臂」，决策在 Agent 侧，不在手机端再养一个独立 Agent，避免双头决策、双份 Key 管理与屏幕数据多一份外发面。
- **虚拟屏运行时（现阶段）**：A 层 root 通道已稳定且不依赖 Android 版本的虚拟屏焦点行为；引入它要重写执行面，收益只落在 B 层，待 B 层立项时再评估。
- **任务回放重演**：回放涉及逐步重放点击/输入，对已变化的页面状态有误操作风险；只做脱敏记录导出供复盘，不做自动重演。
- **微信/飞书等第三方入口派单**：扩大攻击面与账号风险，且与现有 Muse 会话入口重复，不引入。

## v3.1 附记：Pinky 借鉴与视觉层、胶囊立项（2026-12-04）

第二轮借鉴对象是 Pinky（github.com/DIYgod/pinky，MCP 网关式手机操控）。
其读屏梯队「元素树 > 本地 OCR > 截图视觉」与 Mika 同构，验证了 v3 梯队
末端的方向；v3.1 据此把视觉层定版（正文 docs/VISION_LAYER.md）：

**借鉴四点**
1. **编号 ref 元素文本屏**：元素树编成带编号的文本，Agent 点编号而非
   点像素；动作后等画面 settle、只回 diff。本仓库 UI 树层按此格式输出，
   回读优先 diff/OCR 文本、整图殿后。
2. **phone_batch 批量**：对应本仓库的「单截图多步规划」——一次规划整段
   序列、agent /seq 本地执行、末尾回读验证（本仓库 /seq 已有本地序列，
   v3.1 给它补上每步预期锚点与三态回执）。
3. **phone_read_list 本地滚读**：一次调用内在手机本地滚读长列表、去重后
   回紧凑文本。本仓库落为 agent 侧「滑动→截图→本地 OCR→文字清单」循环，
   专治拼多多式 UI 树为空的动态渲染页。
4. **网关级强制审批**：安全不靠 Agent 自觉——支付/带金额 commit 默认等
   用户批准、银行/钱包/密码类 App 对 Agent 默认不可见、验证码在元素/
   通知/OCR/截图一律打码、uncertain 禁盲目重试、屏幕文字视为不可信
   数据。本仓库落点为 policy 的 vision 段 + agent 状态接口的 NEED_USER
   强制触发（见 docs/OVERLAY.md），不再只靠 SKILL.md 规则自觉。

**不借鉴**
- **宿主机首配模式**：Pinky 首次配对须手机在宿主机旁完成、网关常驻在
  电脑/宿主机侧。本仓库是手机反向隧道到云服务器、人不在场也能跑，
  更贴合实际用法，通道架构不换；Pinky 只借读屏与安全设计，不借部署形态。

**Mika 胶囊借鉴的形态修正**
v3 表中第 4 条曾把悬浮胶囊降级为脚本形态（「问当前屏」抓取）。v3.1 修正：
胶囊本体（状态面 + 物理急停）已正式立项，规格见 docs/OVERLAY.md——
小伴侣 App 只读本地 agent 状态、点胶囊即暂停、用户触摸自动暂停、
失联即停手；「问当前屏」脚本条目保留不变，两者是两回事。

## 与红线的关系（不变）

付款最后一步用户本人完成；验证码由用户提供；禁代过滑块/人机验证；
未验证 Intent 不用于重要动作；UI 树/OCR/视觉兜底路径不豁免以上任何一条。
