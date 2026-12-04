# muse-phone-control

**让 AI Agent 不止给建议，还能替你在自己的设备上动手办事。**

muse-phone-control 是一个让 Muse 操控用户自有设备的 Skill + 安装器，解决的是
Agent 碰不到设备这层壁垒：订外卖、订机票、买东西这些事都在手机 App 里，光聊天办不成。
主线是已 root 安卓手机——手机主动开反向 SSH 隧道到云服务器，Agent 经隧道用 adb、
Intent 深链和手机本地 agent 操作，代码级优先，视觉识别只作有条件兜底；平板是无 root
第二终端（能力受限）；Windows 电脑走 Tailscale + SSH 与桌面 agent（模板，未完成真机
验证）。仓库根目录即 SKILL.md，配一键安装器（体检→配置→部署→自检）。装好后你一句话
交代任务，Agent 全程操作，只在付款、验证码、方案选择三处停下来问你（默认 Ask 模式）。
**跨设备接管**：操控不绑死在一台设备上——在任何一台手机或电脑上打开网页登录 Muse，就能远程操控你自己的手机（手机/平板/电脑三端互通）。链路延迟决定了它不适合高频实时点按，但正适合 Muse 的长处：定时任务与异步代办——交代一句，它按点自己去办，办完汇报。

它能读到什么：手机里的各类信息都能代码级读取——App 数据与状态、系统信息、日志、文件系统里的底层文件（在你自己的设备、你自己的 root 授权范围内），不是隔着截图猜。它还能与 **DSH Go** 联动：隧道与脚本就跑在 DSH Go 的 proot Ubuntu 环境里，两边配合完成部署、常驻与操控。

愿景一句：像豆包「小豆」那样，一句话把事办了。手机端已真机实测打通；悬浮胶囊已装机验证（圆球形态，头像随当前 Muse 自动注入）。**其他项目有待开发**（更多场景 playbook、更多设备端在路上）。

> muse-phone-control is a Skill + installer that lets Muse operate your own devices.
> A rooted Android phone opens a reverse SSH tunnel to your cloud server; Muse acts via
> adb, Intent deep links and a local agent — code-level actions first, visual recognition
> only as a conditional fallback. An unrooted tablet works as a limited second endpoint;
> Windows support (Tailscale + SSH plus a desktop agent) is templated, not yet verified
> end-to-end. The repo root is the SKILL.md, with a one-click installer. In default Ask
> mode the agent stops only for final payment, verification codes, and option selection.
> It reads the phone at code level - app data, system state, logs and
> low-level files under your own root grant - and works together with
> DSH Go, whose proot Ubuntu hosts the tunnel and scripts. The phone flow
> and the overlay capsule are tested on a real device; more projects are
> under development.

## 三端互通与自发操控（愿景与路线图）

三端不是三个孤岛，而是同一个 Muse 手里的一个设备群（跨端调度属路线图，单端能力以各章实测为准）：

- **手机 → 电脑**：在手机上交代一句，Muse 经通道让电脑干重活——处理文件、跑脚本、批量整理，手机只下指令和看结果。
- **手机 → 平板**：给平板下**定时指令**——由 AI 先做时间规划（什么时候、做什么、失败怎么重试），到点自动操控平板执行，适合守时型任务（如到点打开页面领取限时优惠）。
- **自发操控（核心）**：默认 Ask 模式下 Muse 每步都稳着来；**用户显式授权 Autonomous 后，Muse 可以自发操控手机**——自己规划步骤、自己执行、自己验证，不用一步一等指令。授权是用户给的，范围是用户定的；付款、验证码、方案选择这三个停点在 Autonomous 下**依然停**，授权不等于把这三件事也交出去。

## 它是怎么工作的

```
[AI Agent] --ssh--> [云服务器 127.0.0.1:2222] ==反向SSH隧道==> [手机 adb 5555]
                          |                                        |
                          +-- adb 命令 / Intent / agent HTTP ------+
手机本地: KSU service.d 开机拉起 root runner -> chroot 进 proot Ubuntu 跑隧道 ssh (被杀自愈)
         低延迟 agent: Python HTTP 127.0.0.1:18080  /ping /input /shot (token 认证, 动作白名单)
```

操控优先级（定版）：**Intent 深链 > adb 命令 > agent /input > 截图确认**。截图只作状态读不到时的兜底验证。
深链怎么来：从 APK 静态提取 Manifest 入口、dex 路由与控件 id，按开放程度给 App 分级，每条实发验证后才入库——全流程见 `docs/INTENT_OPTIMIZATION.md`。

## 前期需要准备什么

分两档，先看你手里的设备落在哪档（SKILL.md 里有同样的分档，Agent 会先判档）：

**A 档 · root 全功能**（手机主线，能力完整）
1. **一台已 root 的安卓手机**：Bootloader 已解锁，root 方案为 KernelSU（开机自启靠 KSU 的 `service.d`）。Magisk 理论可改，未实测。
2. **手机上装 DSH Go**（或任一带 proot Ubuntu rootfs 的终端环境）：隧道 ssh 跑在它的 rootfs 里。rootfs 里要备好三样软件：ssh 客户端、python3、ffmpeg（agent 和截图压缩要用）；要让 agent 输入中文，手机上再装一个 ADBKeyboard（免费小工具，中文输入靠它广播注入）。
3. **一台有公网 IP 的云服务器**（最低配即可，1 核 1G 足够）：装 OpenSSH server，用作隧道落点和 Agent 的操作台。
4. **一台能 ssh 到服务器的控制端**：你的电脑，或 Muse 的运行环境。

**B 档 · 免 root 子集**（没 root 也能用，别被 A 档劝退）
- 例子就是作者自己的小米平板：无 root，照样当第二终端在用（隧道 + adb 操控、发消息都跑通了，见 `docs/TABLET.md`）。
- 能用的：adb 命令、已验证的 Intent 深链、UI 树读取/定位、截图确认。
- 用不了的（要说清，不许冒充 A 档）：没有 root agent 和开机自启，隧道靠插电不休眠等手段保活、断了要人工拉；真锁屏时截屏是黑的；无线调试类通道重启/换网后要重新配对。
- 一句话：**日常操控 B 档够用，要无人值守的常驻与自愈才需要 A 档。**

软件（控制端/服务器）：`openssh`, `adb (platform-tools)`, `python3`。

账号与密钥：为隧道单独建一个低权限账号 + 一对专用 ed25519 密钥（不要复用你的主力密钥）。

## 小白操作流程（建议照这个顺序，一步一验）

第 0 步 安全须知：先读 `docs/security.md`。全程 adb 只绑 `127.0.0.1`，绝不暴露公网。

第 1 步 填配置：复制 `.env.example` 为 `.env`，填服务器地址、隧道账号、端口（示例值照抄即可）。

第 2 步 服务器端：在服务器上运行 `server/setup-sshd.sh`（建隧道账号、写入 sshd 模板：禁 shell、仅允许反向转发、`ClientAliveInterval 30 / ClientAliveCountMax 2` 回收僵尸会话），把手机的隧道公钥放进该账号的 `authorized_keys`。

第 3 步 手机端：把 `android/` 拷到手机，按 `scripts/install.sh` 的提示把 `service.d` 脚本和 runner 放到 KSU 目录、设置权限，重启手机。

第 4 步 验隧道：服务器上执行 `scripts/doctor.sh`。看到 `adb devices` 里出现设备、agent `/ping` 返回 ok，即隧道通。

第 5 步 第一次操控：在服务器上跑 `scripts/host/adb.sh shell am start -a android.intent.action.VIEW -d "about:blank"` 类似的无害 Intent，或 `scripts/host/agent.sh shot` 截一张图回传确认。

第 6 步 交给 Agent：把本仓库装成 Skill（根目录即 `SKILL.md`），之后对 Agent 说「检查手机连接」「打开某 App」「截图看看」即可，它会按 SKILL.md 的流程调用 `scripts/` 下的脚本。高风险动作（root、发送、删除）它必须先问你。

排障先看 `docs/troubleshooting.md`（含实测踩过的坑：chroot 环境、adb 别名冲突、僵尸会话占端口）。

## 目录

- `SKILL.md` — Agent 入口：能力、前置条件、调用顺序、安全护栏
- `scripts/` — 安装/卸载/体检 + 宿主机与设备端脚本
- `android/` — 手机端载荷：KSU service.d、root runner、本地 agent
- `server/` — 服务器 sshd 模板与安装脚本
- `config/` — 策略示例（Intent/命令白名单）
- `examples/` — 已验证形态的 Intent 模板（占位包名）
- `docs/` — 快速上手（`docs/QUICKSTART.md`）、架构、安全、排障、Intent 深链优化（`docs/INTENT_OPTIMIZATION.md`）、延迟账本（`docs/LATENCY.md`）
- `tests/` — 无设备冒烟测试

## 姊妹项目 · 合璧

- [《史记》· 蒸馏通鉴（shiji）](https://github.com/geisusu/shiji) —— 把抖音 / QQ / 微信三端的全量聊天记录蒸馏成「本纪」（你自己）与「列传」（每个人），
  梗与口头禅的谱系、时间曲线、关系切面、自己都没察觉的盲区，再由 AI 盲测打分给建议，等于一张数字生命卡。

**合璧的逻辑**：muse-phone-control 是手与眼——让 Muse 够得着你的设备、替你动手办事；
《史记》是脑与记忆——让 Muse 记得住你是谁、你和每个人的故事。一个负责操作，一个负责理解，
合起来才是完整的个人 agent：能办事，也懂你。 ——**数字生命的雏形**。

## License
MIT

---

**哪里不完善，就直接让你的 Muse 给你改。** 这个仓库本来就是写给 Muse 读的——文档、脚本、规则都一样。用的过程中发现缺什么、不顺手、跟你的手机对不上，不用自己动手改文件，跟你的 Muse 说一声，它会照着你的情况改好并验证；改完记得让它推回仓库，下一个装的人就直接受益。
