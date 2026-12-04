# 电脑端操控（Windows）：手机+平板之外的第三端

Muse 没有 Windows 桌面端，电脑操控走两条路线，按需要选：
**路线 A 终端级**（Tailscale + SSH）解决文件与脚本；**路线 B 桌面级**
（交互会话里的鼠标键盘 agent）解决点鼠标。两条可叠加。

## 路线 A：Tailscale + SSH（终端/文件，无鼠标）

小白版，一步一验：
1. 电脑装 Tailscale，用 Google 账号登录；记下它分配的 `100.` 开头虚拟 IP。
   验：Tailscale 图标显示已连接、能看到自己的设备名。
2. Tailscale Preferences 里勾 **Run unattended**（无人值守），这样锁屏/
   注销后通道还在。验：设置保存后重启 Tailscale 仍自动在线。
3. 管理员 PowerShell 启用 Windows OpenSSH Server，并确认服务状态
   Running。验：本机 `ssh localhost` 能连（或服务列表里 OpenSSH SSH
   Server 为 Running）。
4. 把 Muse 的 ed25519 **公钥**写入两处：用户目录 `~/.ssh/authorized_keys`
   与系统级 `C:\ProgramData\ssh\administrators_authorized_keys`（管理员
   账号走系统级那份）。权限报错时用管理员 CMD 的 `icacls` 修 ACL，
   以「成功处理 1 个文件」为准。验：Muse 侧 ssh 免密登录成功。

连通后 Muse 能：读写文件、跑终端脚本、装开发工具（如 Codex/Claude Code）。
注意：**电脑关机就不可连**；建通道不需要代理；Tailscale 登录密钥约半年
到期，到期要重新授权一次。

### 能力边界（必须写清）
SSH 服务跑在 **Session 0**（服务会话），碰不到已登录用户的交互桌面：
看不到窗口、点不了鼠标。需要点鼠标走路线 B，不要拿 SSH 硬凑。

## 路线 B：鼠标键盘代码层（桌面 agent）

原理：一个小 agent 跑在**已登录的交互用户会话**里（任务计划程序
「登录时启动」或启动文件夹拉起），它才能调 user32 做真实的鼠标键盘动作。

- 监听：只绑 `127.0.0.1` + token 认证；远程访问经 SSH `-L` 端口转发
  或 Tailscale 内网，**绝不裸露公网**。
- 动作集：`move / click / double / right / drag / scroll / type / key /
  screenshot / foreground`。
- 坐标来源：截图 + 视觉 grounding（复用手机端视觉层 v3.1 规则，
  docs/VISION_LAYER.md）；执行前先验前台窗口是不是目标程序。
- 中文输入：走剪贴板粘贴（设剪贴板 → Ctrl+V），不逐字敲拼音。
- 停顿点沿用全局红线：付款 / 验证码 / 滑块 / 银行类停下问用户；
  默认 Ask 模式，高风险动作要确认；Autonomous 须用户显式开启才生效。

实现模板两份（等价，选一）：
- `pc/pc_agent.ps1` — PowerShell + .NET P/Invoke user32（SetCursorPos、
  SendInput/mouse_event、keybd_event、SendKeys 思路，中文走剪贴板）
- `pc/pc_agent.py` — Python ctypes 同等实现（需在交互会话运行）

## 路线 C（索引，不展开）
MuseLink 是另一条现成连接器路线：据用户转述，其朋友已实测可用、能连
电脑（2026-12-05）。本机通道尚未亲自验证，等用户明确发话时先验通道
（能连什么、能执行到哪一层）再纳入使用，不在本仓库复刻它的实现。

## 安全（电脑端专条，另见 docs/security.md）
- 无人值守 + 全自动执行 = 任何拿到通道的人都能操作这台电脑：SSH 只许
  公钥、禁密码登录；agent token 随机生成、动作白名单、日志脱敏。
- Tailscale 侧：开 ACL 最小化设备互访；密钥到期重授权时顺手审计设备列表，
  退役设备及时移除。
