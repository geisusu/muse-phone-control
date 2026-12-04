# 悬浮胶囊伴侣 App（android/companion）

> **状态：已实现并真机验证（2026-12-05 li 验收「可以了，就这样」）**
> 伴侣 App 已装机：点亮 / 点击暂停 / stop 三条链路真机实测通过；
> 形态为圆球 v2（球面 = 当前 Muse 头像，部署时自动注入；状态靠外圈
> 状态环），展开为横向胶囊，停点才弹卡片。详见下文圆球形态与头像注入。


极小 Kotlin App，是手机本地 agent（`127.0.0.1:18080`）的**状态面 + 急停按钮**：
只显示状态、只回调用 `/pause` `/resume` `/stop`，不含任何任务执行逻辑。
规格见 `../../docs/OVERLAY.md`。

- 包名：`com.muse.phonecontrol.companion`
- minSdk 26 / targetSdk 34 / compileSdk 34
- 依赖只有 AndroidX Core KTX + Kotlin 标准库，无第三方库，方便离线构建。

## 构建

需要 JDK 17 + Android SDK（platform 34、build-tools 34）。

```bash
cd android/companion
# 首次（本目录未带 wrapper 时任选其一生成/使用系统 gradle）：
gradle wrapper --gradle-version 8.7   # 或直接用系统 gradle
./gradlew assembleDebug
# 产物：app/build/outputs/apk/debug/app-debug.apk
```

安装：

```bash
adb install -r app/build/outputs/apk/debug/app-debug.apk
```

## 安装后授权步骤

1. 打开 App（授权引导页），点「去授权悬浮窗」，在系统设置页打开本应用的悬浮窗开关。
   - 命令行等价（root/ADB，可选）：

     ```bash
     adb shell appops set com.muse.phonecontrol.companion SYSTEM_ALERT_WINDOW allow
     # 部分 ROM 还需要：
     adb shell settings put global overlay_permission_forced 0
     ```

2. 回到 App，确认「悬浮窗权限」显示「已授权」。
3. Android 13+ 首次启动前台服务时如系统询问通知权限，允许即可（通知仅作保活，文案为「Muse 手机操控状态」）。
4. 点「启动悬浮胶囊」。无任务时胶囊隐藏（IDLE），任务开始后自动出现。

开机自启由 KSU `service.d` 脚本顺带 `am startservice` 拉起（见仓库 `android/service.d/` 的落点说明），App 本身不注册开机广播。

## Token 配置

胶囊读状态走 `GET /state`，需要 agent 的 Bearer token；急停 `POST /pause` 是回环免 token，不受影响。

1. 在 agent 侧拿到 token（服务器/手机 agent 的既有 token 配置，勿写进任何仓库文件）。
2. 打开 App，在「Agent token」输入框粘贴，点「保存 token」。
   - token 只存本 App 私有 SharedPreferences（`companion_prefs`），不落日志、不外发，除 `127.0.0.1:18080` 外不发往任何地址。
3. 未保存 token 时胶囊显示灰态「未配置 token」；此时单击胶囊仍可 `/pause` 急停，
   但「继续」不可用，长按结束会退化为暂停并在面板给出提示。

## 设计说明（视觉标准，li 2026-12-04 定）

- **层级**：主色品牌蓝 `#5B8DEF`。眯眼测试只剩一个主焦点——一级信息（状态词 + 当前动作）15sp 粗体白色；辅助信息（步数 / 时长 / 通道提示）一律 11sp 小号浅灰（`#B3FFFFFF`）。组间留白大于组内（面板内边距 20dp、组间距 16dp > 组内 8–12dp）。图标克制：只有状态色点一个图形元素，不加任何多余图标。
- **胶囊形态**：全圆角 pill（圆角 = 高度一半），深色半透明毛玻璃近似——`WindowManager` 悬浮层做不了真 backdrop blur，用深色半透明底（状态色 55% 混入 `#1B2230` 深底、alpha `0xE6`）+ 1dp 半透明白描边（`#59FFFFFF`）模拟。状态色点带呼吸动效（`ValueAnimator` 驱动 alpha 1→0.55 + scale 1→1.3，0.9s 往返），只在 OPERATING / NEED_USER 时呼吸，其余状态静止。
- **过渡不跳变**：状态切换时 pill 底色用 `ArgbEvaluator` 250ms 渐变到新状态色调；胶囊出现/消失做 alpha + 水平平移（220/200ms）；展开面板与 NEED_USER 底部卡片做 alpha + 竖直平移滑入滑出（约 250/200ms）。轮询 500ms 重渲染时动画只在真正的可见性/颜色变化时触发，不会反复重播。
- **展开面板**：圆角卡片 20dp（≥16dp 要求）+ `elevation 8dp` 柔和阴影 + 背景浅色竖直渐变，内边距成组排布。
- **美观不牺牲急停**：胶囊高度 48dp，单击暂停的命中区域即整个胶囊（≥44dp）；所有动画都在渲染层，点停的 `/pause` 调用不等待任何动画完成。

## 交互速查

| 操作 | 行为 |
|---|---|
| 单击胶囊 | `POST /pause`（免 token）→ 变 PAUSED 并展开面板（任务标题 + 最近 5 步 + 继续/结束任务/收起） |
| 长按胶囊 ≥600ms | `POST /stop` 结束任务（带 token；无 token 时退化为 `/pause`） |
| 拖动胶囊 | 移动位置（移动超阈值不算点击） |
| NEED_USER | 自动展开底部卡片并震动一次：付款 / 验证码 / 方案选择三型，文案与按钮见 `docs/OVERLAY.md`。付款卡片只有「我来付款」（=暂停并交还手机），**没有任何能确认付款的按钮** |
| DONE | 绿色「完成 · 结果已回 Muse」，显示 3 秒后隐藏 |
| 轮询连续 3 次失败 | 灰红「agent 无响应」 |

## 预构建 APK

`release/muse-companion.apk` 是已在真机装机验证过的构建成品
（圆球 v2），安装器经 `scripts/install_companion.sh` 直接安装它，
最终用户不需要自己构建。改了源码后请重新构建并替换此文件。
