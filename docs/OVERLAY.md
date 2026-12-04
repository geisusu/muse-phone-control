# 悬浮胶囊（v3.1 立项定版，2026-12-04）

> **状态：已实现并真机验证（2026-12-05 li 验收「可以了，就这样」）**
> 伴侣 App 已装机：点亮 / 点击暂停 / stop 三条链路真机实测通过；
> 形态为圆球 v2（球面 = 当前 Muse 头像，部署时自动注入；状态靠外圈
> 状态环），展开为横向胶囊，停点才弹卡片。详见下文圆球形态与头像注入。


定位：胶囊是手机本地 agent 的**状态面 + 物理急停按钮**，不是装饰。
服务器在云端操控，胶囊在手机本地显示，点它就能停。状态源只认手机本地
agent（127.0.0.1:18080），**不依赖隧道**——隧道断了胶囊照样能显示、能暂停。

借鉴：Mika 悬浮胶囊的形态、Pinky「用户触摸即接管暂停」的纪律。
本文件是实现规格；真机实现另行排期，本次只立项定版。

## 胶囊本体

### 圆球形态（v2 定版，2026-12-05 li 拍板，取代初版药丸）

默认态是一个 **52dp 小圆球**，半贴右边缘中上部，可拖动吸附：

- **球面 = 正在干活的那个 Muse 的头像**（圆裁，见下「头像注入」），
  不是文字、不是图标——眯眼测试只剩一张脸 + 一圈颜色
- **状态只由球外圈的状态环表达**：OPERATING 品牌蓝 #5B8DEF 呼吸环、
  PAUSED 琥珀环、NEED_USER 橙红环、DONE 绿环、ERROR 灰红环；
  球上不写任何文字
- 任务细节（目标 App、动作一句话、步数/时长、最近 5 步）收进
  **展开面板**：单击球 = 暂停 + 展开面板；长按球 = 结束任务
  （交互语义与初版一致，不因换形态而变）
- NEED_USER 三停点仍自动展开底部卡片（信息量塞不进一个球）

初版药丸（色点 + 两行文字）已于 2026-12-05 凌晨真机实证可用
（点亮/点击暂停/stop 三次通过），圆球为其形态升级，状态机、
协议、急停链路全部不变。

## 头像注入（li 定版：用每个用户自己的 Muse 形象）

圆球的脸**不写死任何个人形象**，APK 与仓库源码只内置一个通用
Muse 默认头像占位（品牌蓝圆盘 + 白色 M，运行时生成）。头像是
**实例注入项**：

- 伴侣 App 读头像文件的顺序：① App 私有目录 `files/avatar.png`；
  ② 共享回退 `/data/adb/phone_tunnel/companion_avatar.png`。
  读到就圆裁显示，读不到用默认占位；文件 mtime 变化时自动重载，
  换头像 = 换文件，不用重打 APK
- 注入由 **Muse 侧在部署时全自动完成**，最终用户零操作：
  安装器把「当前这个 Muse 实例自己的头像图」推到上述位置；
  `scripts/doctor.sh` 每次运行时比对本地头像（`MUSE_AVATAR_FILE`
  指向的 PNG）与手机副本的 sha256，不一致自动同步——用户给他的
  Muse 换了头像，球自动跟着换
- 因此别人装上这个 Skill，球上是他们自己的 Muse 的脸；li 这台
  演示注入的是哈妮斯头像，那是实例配置，不是产品资产，
  仓库里不存这张图

## 五态文案表

圆球形态下，「颜色」列即球的状态环颜色；「文案」列是展开面板 /
停点卡片里的文案（球面本身无文字）。

| 状态 | 颜色 | 文案 | 行为 |
|---|---|---|---|
| OPERATING 正在操作 | 品牌蓝 #5B8DEF，色点呼吸脉冲 | 目标 App + 当前动作 | 任务开始出现，结束消失 |
| PAUSED 已暂停 | 琥珀色 | 「已暂停 · 点展开可继续/结束」 | 不自动消失，等用户处理 |
| NEED_USER 等你确认 | 橙红，轻微闪烁 + 震动一次 | 见三停点卡片 | 自动展开成底部卡片 |
| DONE 已完成 | 绿色 | 「完成 · 结果已回 Muse」 | 3 秒后自动收起消失 |
| ERROR 断线/异常 | 灰红 | 「连接中断，已自动停手」 | 不消失，直到用户点掉或连接恢复 |

## 三停点卡片（NEED_USER 时展开）

进入 NEED_USER 的顺序不能反：**agent 先暂停执行队列，再展开卡片**；
震动一次 + 状态色闪烁，不持续响铃。

- **付款**：标题「已到付款页」+「订单已备好，最后一步请你付」+
按钮只有 `我来付款`（= 暂停 agent + 把目标 App 拉到前台交给用户，
胶囊切 PAUSED）与 `取消任务`。**胶囊自身永远不出现「确认付款」按钮**，
防误触代付。
- **验证码**：标题「需要验证码」+「已暂停，输入后点继续」+
按钮 `我已输入，继续` / `取消任务`。胶囊**不读、不显示、不代填**验证码。
- **方案选择**：标题「需要你选」+ 问题一句话（如「两个航班，选哪个？」）；
选项不在胶囊里硬塞，点 `去选择` 跳回 Muse 对话里选（带上下文）；
胶囊保持 NEED_USER，直到服务器收到选择后下发继续。

## 急停（kill switch，双通道）

- **单击胶囊 = 立即暂停**：伴侣 App 向本地 `POST 127.0.0.1:18080/pause`
（本机回环调用，不走隧道）。agent 收到后置 PAUSED 并写状态文件；
`/seq` 在**每一步之间检查暂停标志**，当前步做完（单步几百 ms 内）即停，
未执行的步留在队列里可续跑。
- **双通道保险**：HTTP 标志之外，runner 的文件 IPC 目录另写 `PAUSE`
标志文件；android_runner.sh 执行每条 input 前检查该文件，存在则拒绝
执行并回执 `paused`。任一通道挂了，另一个还能停。
- **反馈时限**：点击后 **500ms 内**胶囊必须变琥珀色 PAUSED；超过 1 秒
未确认，第二次点击升级为强停——伴侣 App 以 root（su）停掉并拉起
agent（runner 托管重启），宁可重启 agent 不可停不下来。
- **长按胶囊（≥600ms）= 结束任务**：`POST /stop`，清队列、
状态置 DONE-ABORTED、胶囊收起。
- **展开面板**（暂停并展开一步到位，暂停无副作用且可恢复）：最近 5 步
记录（时间 + 人话动作 + 结果）、本次任务一句话目标、按钮
`继续`（POST /resume，服务器确认后才真续跑）/ `结束任务` / `收起`，
一行小字显示通道状态（隧道/agent 是否正常）。

## 用户触摸自动暂停（双信号）

任一触发即自动暂停切 PAUSED，文案注明「检测到你在用手机，已停手」；
**暂停后不自动恢复**，必须用户点胶囊「继续」或在 Muse 对话里说继续。

- **信号 A（主）触摸事件监听**：root runner 以 `getevent` 监听触摸屏
设备节点。难点是区分 agent 注入与用户真手指：agent 每次经 runner
注入前后打时间戳窗口（注入前后 300ms 内的事件视为自己的），
窗口外的触摸事件 = 用户触摸 → 触发暂停。滑动同理。
- **信号 B（兜底，先落地）前台包名突变**：agent 在 /seq 每步前本来
就要验前台包名；若前台 App 既不是目标 App、也不是系统弹窗/输入法等
白名单过渡组件，且不是 agent 自己刚拉起的 → 判定用户在操作，
立即暂停。这条不依赖 getevent 的机型差异。

## 状态同步协议

### 单一事实源：agent 状态机 + 状态文件双写

agent 维护状态机，每次状态变更同时更新内存并**原子写**状态文件
（写临时文件后 rename），路径（root 私有目录）：
`/data/adb/phone_tunnel/agent_state.json`

```json
{
"task_id": "t-20261204-001",
"state": "OPERATING | PAUSED | NEED_USER | DONE | ERROR | IDLE",
"need_user_type": "payment | captcha | choice | null",
"task_title": "订一份常吃的外卖",
"target_pkg": "<package name>",
"target_app": "美团外卖",
"action_text": "正在选店：老乡鸡",
"step": 3, "total_steps": 7,
"started_at": 1764810000, "updated_at": 1764810042,
"pause_reason": "user_tap | user_touch | fg_change | heartbeat_lost | null",
"recent_steps": [{"ts": 1764810030, "text": "打开美团外卖", "result": "ok"}]
}
```

（recent_steps 只保留最近 5 步；示例中的时间戳与包名为格式示意，非真实值。）

### 接口（agent 新增，沿用现有 token 认证）

| 接口 | 用途 |
|---|---|
| `GET /state` | 伴侣 App 轮询读取当前状态 |
| `POST /task/start` | 服务器开任务：task_id / task_title / target_pkg / target_app / total_steps，点亮胶囊 |
| `POST /task/update` | 每步执行前后更新 action_text / step |
| `POST /task/need-user` | 三停点触发：need_user_type + action_text；agent 先暂停再置 NEED_USER |
| `POST /task/finish` | 任务结束 → DONE，胶囊 3 秒后收起，状态回 IDLE |
| `POST /task/heartbeat` | 服务器心跳（见下） |
| `POST /pause` | 暂停。**仅此一个接口允许本机回环免 token 调用**（急停优先于认证；resume/stop 不免） |
| `POST /resume` | 恢复（服务器确认后调用） |
| `POST /stop` | 结束任务、清队列 |

### 谁读、心跳与断线

- **读**：伴侣 App 只读——以 500ms 间隔轮询 `GET 127.0.0.1:18080/state`
（本机回环，流量与耗电可忽略，不走隧道）。
- **恢复**：状态文件是 agent 崩溃重启后的恢复源：agent 启动时读回
状态文件，任务未完则以 PAUSED +「agent 已重启」呈现，不假装还在跑。
- **心跳**：任务进行中服务器每 5 秒经隧道调 `POST /task/heartbeat`。
agent **15 秒未收到心跳**（隧道断/服务器挂）→ 自动暂停队列 →
置 ERROR、`pause_reason=heartbeat_lost` → 胶囊显示「连接中断，
已自动停手」。原则：**失联 = 停手**，不让 agent 在没人看着的情况下
自己跑完。超时秒数配置见 config/policy.example.json 的 overlay 段。
- **agent 本地挂了**：伴侣 App 轮询 /state 连续 3 次失败 → 胶囊显示
「agent 无响应」灰红态，并可一键经 su 拉起 agent（runner 已有托管）。

## 实现路线对比

| 路线 | 做法 | 工作量 | 可靠性 | 定位 |
|---|---|---|---|---|
| A 通知/Toast | agent 用 `cmd notification post` 发常驻通知，状态变化更新同一条 | 最小，零新 App、零新权限 | 低：Toast 不常驻；通知栏不显眼、MIUI 有折叠/延迟；无自有 App 做不出可靠的「点通知即暂停」 | Phase 0 占位，**急停不达标，不作正式方案** |
| B 小伴侣 App | 极小 Kotlin App：单 Activity 授权页 + 前台 Service + WindowManager 悬浮 View（SYSTEM_ALERT_WINDOW）；Service 轮询 /state 渲染三态 UI，点击/长按回调 agent 接口；开机由现有 KSU service.d 顺带 `am startservice` 拉起 | 中，约 1–2 天，悬浮窗三态 UI 是主要成本；首次手动授予悬浮窗权限为默认路径（root `appops set` 授权只作安装器可选步） | 最高：本地回环不吃隧道；前台 Service + root runner 看门狗双保活；急停时延可控（本地 HTTP <50ms + 步间检查） | **正式方案**，可跳过 C 原型直接做 |
| C 现成工具原型 | Tasker/MacroDroid 悬浮场景读状态文件刷新，点击配置为 curl 调 /pause | 小到中，原型半天 | 中低：多一层闭源第三方依赖，保活/白名单/版本不可控，动态五步记录难做像样 | 验证交互的原型工具，**可跳过**。Termux:Float 只适合终端文字、DSH Go 无悬浮窗能力，均排除 |

伴侣 App 是纯显示/输入端，**不持有任何执行能力**，所有执行仍走
agent + runner，权限面不扩大；agent 挂了它显示 ERROR 态，不假装正常。

## 分发方式（li 2026-12-04 拍板：用户不单独下载 APK）

最终用户**不能被要求「再单独下一个 APK 才有悬浮窗」**。定版分发：

- 构建好的伴侣 App APK 随 Skill 仓库一起分发，固定位置：
  `android/companion/release/muse-companion.apk`（与源码同仓，版本随仓库走）。
- 由安装器顺带装：`scripts/install.sh` 流程在部署 agent 的同一步，
  经可选步骤 `scripts/install_companion.sh` 检测手机上未装才执行
  `adb install` + root `appops set --uid <pkg> SYSTEM_ALERT_WINDOW allow`，
  已装同版本则跳过。用户无须自己找 APK、自己下载，只在系统弹出
  安装确认时点一次。
- token 配置同理不让用户手抄：安装步骤把 agent token 写进伴侣 App
  可读的配置（安装时经 adb 写入 App 私有目录或首次启动从 agent 本地
  文件读取），引导页只显示「已配置/未配置」状态。

## 落点（实现时动这些，本次不动）

| 位置 | 改动 |
|---|---|
| `android/runner/agent.py` | 状态机 + 上表全部新接口；/seq 步间检查暂停标志；状态文件原子写与启动恢复 |
| `android/runner/android_runner.sh` | 每条 input 前检查 PAUSE 标志文件；getevent 触摸监听（信号 A）+ 注入时间窗打标；信号 B 接入暂停回调 |
| `android/service.d/`（现有 KSU 脚本） | 顺带拉起伴侣 App 的前台 Service；agent 与 App 双向看门狗 |
| `android/companion/`（新建） | 伴侣 App 源码：悬浮窗三态 UI、/state 轮询、手势、授权引导页 |
| `scripts/host/agent.sh` | 新增 `task start/update/finish/pause` 子命令供服务器侧 playbook 调用 |
| `config/policy.example.json` | overlay 段：自动暂停开关、触摸监听开关、心跳超时秒数、胶囊默认位置 |
| `SKILL.md` | 已加规则：任务开始先 task start 点亮胶囊、三停点必须经 /task/need-user 触发 |
| `tests/smoke.sh`（远期） | 加 /state 结构校验、/pause 后 /seq 真停的模拟校验（不依赖真机部分） |

## 验收标准（真机逐条过）

1. **出现且信息对**：服务器发起任意任务，真正开始执行前胶囊已出现，
目标 App、动作句与实际步骤一致，步数随时长在动。
2. **点停真停可续跑**：执行中点胶囊，500ms 内变琥珀 PAUSED，手机上
动作真实停止（以 /seq 多步任务中途点停验证：后续步不再执行，
agent 日志步数对得上）；点「继续」后从断点续跑。
3. **触摸自动停不自恢复**：执行中用户自己拿起手机点开别的 App，
胶囊自动切 PAUSED 且文案写明「检测到你在用手机」；用户不点继续，
任务永不自恢复。
4. **停点变样且无付款按钮**：构造走到付款页的任务，胶囊自动展开
付款卡片且 agent 已先暂停；胶囊上找不到任何能完成付款的按钮；
点「我来付款」后目标 App 在前台、agent 保持 PAUSED。
5. **断线表现**：执行中断开隧道，15 秒内胶囊变 ERROR「连接中断，
已自动停手」，手机端无后续动作；隧道恢复后可经服务器重新接管
或由用户结束。
6. **完成收起**：任务正常完成，胶囊变绿显示完成，3 秒后消失，
Muse 对话侧收到结果。
7. **agent 崩溃**：执行中 kill agent，胶囊 2 秒内显示无响应态；
agent 被 runner 拉起后胶囊显示 PAUSED + 已重启，不显示假 OPERATING。
