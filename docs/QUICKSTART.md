# 小白快速上手（10 分钟版）

目标：装好之后，你对 Muse 说一句「帮我给文件传输助手发条测试消息」，
手机十几秒内自己把事办完。你只需要准备三样东西，其余照着勾。

## 你要准备的

- [ ] 一台 **已 root 的安卓手机**（KernelSU，开机自启靠它的 service.d）
- [ ] 手机上装了 **DSH Go**（或任何带 Ubuntu rootfs 的 proot 环境）
- [ ] 一台 **有公网 IP 的云服务器**（最低配就行）+ 能 SSH 上去的终端

## 四步装完

**第 1 步 · 生成配置（不用手填）**
直接跑 `scripts/install.sh config`：它会问你服务器地址、SSH 用户，
并让你确认手机上 proot 环境的 rootfs 路径——用 DSH Go 的直接回车
（默认就是 DSH Go 的真实路径 `/data/data/io.github.ccch1mneyyy.dsh_app/files/runtime/rootfs`），
用别的 proot App 就填它数据目录下的 rootfs 路径。agent 口令与隧道
密钥都由它自动生成，不用自己编。

**第 2 步 · 服务器端（安装器代劳）**
跑 `scripts/install.sh server`：它把第 1 步在控制端生成的隧道公钥
装到服务器的隧道专用账号上，并写好安全配置（禁 shell、只允许
反向转发到指定端口、僵尸会话自动回收）。密钥是控制端生成的，
不要去手机里找另一把钥匙。手动路线见 `server/setup-sshd.sh`
（给它一个公钥文件参数，它会连公钥一起写好）。

**第 3 步 · 手机端（安装器代劳）**
USB 或局域网连上手机后跑 `scripts/install.sh phone`：它把
service.d 开机脚本、隧道 runner、agent、Android 侧执行器
（android_runner）一并推到手机并写好 rootfs 路径配置（mpc.env），
然后重启手机一次。重启后隧道、agent、执行器会自己起来，
不用手动开。前置：rootfs 里要有 ssh 客户端、python3、ffmpeg；
要输入中文，手机上先装好 ADBKeyboard（免费小工具）。

**第 4 步 · 体检**
在控制端运行 `scripts/doctor.sh`。全绿会显示三行大白话：
「隧道通」「手机在线」「agent 在线」。哪行红了，照
`docs/troubleshooting.md` 对应条目处理，都是实测过的坑。

## 第一个任务（验证你装好了）

对 Muse 说：**「用微信给文件传输助手发一条测试消息」**。
正常的话：手机 1–2 秒内打开微信，约 10–20 秒后消息发出，
Muse 会告诉你全程耗时。背后的打法在 `examples/wechat_send.py`，
想自己改着玩就看它——改收件人和内容只是换两个参数。

## 三条安全须知（先看再用）

1. adb 端口只绑 `127.0.0.1`，**永远不要暴露到公网**。
2. 付款、验证码这类最后一步永远是你本人点，agent 只做到确认页。
3. 你正在用手机时，自动化会自己停手——它动手前会先看前台是谁。

想理解原理看 `docs/architecture.md`；想知道为什么这样设计得快，
看 `docs/LATENCY.md`；想给更多 App 做深链优化，看
`docs/INTENT_OPTIMIZATION.md`。
