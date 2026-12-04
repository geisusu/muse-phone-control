# Playbook 与 /seq 序列接口

## /seq：整串动作一次下发（agent 接口，2026-12-04 实测落地）
多步任务不要远程一步一往返。用 agent 的 `POST /seq` 把整串动作
（tap / swipe / key / wait / start / text / ime / shot 等）一次下发，
手机本地顺序执行。实测：wait+截图整串约 1.6s；微信 7 步发送序列本地
执行约 5.2s（逐步远程打法是分钟级，账见 docs/LATENCY.md）。

调用入口：`scripts/host/seq.sh '<json steps>'`。

### /seq 的硬规矩
- **中文 JSON 必须 ensure_ascii=False**：agent 写 cmd.json 给 runner 时
  若把中文转成 \uXXXX 转义，runner 解析端会出问题——这是实测踩过的坑，
  agent.py 里已固定 ensure_ascii=False，不要改回去。
- **执行前后各验一次前台包名**：开始前确认目标 App 在前台、结束后确认
  落点；用户正在用这台手机（前台是别的 App 且有交互）时**立即中止**，
  不跟用户抢屏幕。
- **UI 树只头尾各抓一次**：开头定位、结尾验证；中间步用缓存坐标
  （examples/device_profile.example.json）。动态渲染抓空树直接转视觉层。
- /seq 执行中每步前检查暂停标志（/pause /resume /stop），用户喊停能真停。

## wx_send2：微信发送 playbook（examples/wechat_send.py）
参数化收件人/内容，流程：验前台包名 → 状态归一化循环（退出聊天/回列表顶，
有界步数）→ 缓存坐标定位会话 → 一条 /seq 完成（点会话 → 点输入框 →
ADBKeyboard 广播输中文 → 发送 → 切回原输入法）→ 尾部抓树验证消息上屏。
新设备首跑无档案时回退到抓树定位，并把实测坐标回写设备档案。
