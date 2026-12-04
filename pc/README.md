# pc/ — Windows 桌面 agent 模板

两份等价实现，任选其一。都必须运行在**已登录的交互用户会话**中
（Session 0 的服务里跑看不到桌面、点不动鼠标）。

启动方式（任选）：
- 任务计划程序：触发器「登录时」，运行 pc_agent.ps1 或 python pc_agent.py
- 或把快捷方式放进启动文件夹（shell:startup）

访问方式：agent 只监听 127.0.0.1:<port> 并校验 token。远程经
`ssh -L 18711:127.0.0.1:18711 user@host` 转发，或在 Tailscale 内网直连
该机 100.x 地址的回环映射方案（按 docs/COMPUTER_CONTROL.md 路线 B）。

动作协议：POST /action，JSON 如 {"action":"click","x":100,"y":200}，
header 带 Authorization: Bearer <PC_AGENT_TOKEN>。
GET /screenshot 返回 PNG（base64 JSON）；GET /foreground 返回前台窗口标题。
