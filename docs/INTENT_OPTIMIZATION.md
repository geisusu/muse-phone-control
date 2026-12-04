# Intent 深链优化：从 APK 提取到实测入库

操控优先级定版：**Intent 深链 > UI 树定位 > agent 输入 > 截图**。
坐标点击是最差的手段——分辨率、版本、弹窗一变就失效。Intent 是 App 自己
声明/内置的正式入口，一条命令直达目标页，快、稳、不依赖界面状态。
本文档是把这套优化方式做成可复现流程：**提取 → 分级 → 实测 → 入库 → 回退梯**。

## 一、提取流水线（每个 App 一个包）

在手机本地（proot Ubuntu）对目标 APK 做静态提取，产物固定 6+2 个文件：

| 文件 | 来源 | 用途 |
|---|---|---|
| `deeplinks.txt` | AndroidManifest 的 intent-filter（VIEW/BROWSABLE） | 对外正式入口，**可信度最高** |
| `routes_all.txt` | classes*.dex 字符串抽取，过滤伪 scheme | App 内部路由全集，量大但需实测筛选 |
| `ids.txt` | res/layout 静态控件 id，按关键词分组 | UI 树定位的抓手 |
| `dumpsys.txt` | `dumpsys package <pkg>` | 入口与权限的交叉核对 |
| `summary.txt` / `digest.md` | 自动汇总 | 规模、scheme 分布、分组命中数 |
| `apk_path.txt` | `pm path` | 溯源 |
| `intents.md` | 人工整理 | 本 App 的可用深链清单与状态（已验证/未实测） |
| `TEST_LOG.md` | 实测记录 | 每条实发验证的落点证据 |

ids 分组关键词固定一套：`price / cart / order / search / pay / send / msg /
sku / buy / title / chat`——分组命中数直接决定这个 App 的 UI 自动化可行性
（例：外卖类 App 的 price+cart+order 命中多，查价/购物车定位就有抓手；
命中为 0 的多半是动态渲染引擎——如 Lynx——运行时 id 不在静态资源里，
只能走运行时 UI 树文本匹配或视觉）。

提取注意：
- 加固/资源异常的 APK 用 `apktool -s` 可能抽不到 dex，先换 `--no-res` +
  aapt2 再下「抽不到」的结论，不要误判为加固。
- 静态 id 只是「可能存在」：动态化页面不会出现在静态布局里。

## 二、App 分级（决定打法，不一刀切）

提取完先按入口开放程度分级，两类的打法完全不同：

**A 类 · 开放入口（Manifest 正式声明对外 scheme）**
深链是设计给外部调起的，adb 外部 Intent 正常路由。
实测样本：闲鱼 `fleamarket://`（304 条，`fleamarket://item?id=<id>`
实发直达商品详情页，已验证）、淘宝（对外 scheme 为 `tbopen`，内部另有
`taobao://`）、Telegram `tg://`（125 条，完整）、美团 `imeituan://`
（dex 内 645 条）、美团外卖 `meituanwaimai://`（25 条，与主 App 共享
`imeituan://` 50 条）——后两者 2026-12-04 完成提取，待实测。

**B 类 · 封闭 App（主 scheme 未声明或被来源过滤）**
深链基本走不通，不要耗在深链上，直接走 UI 树/视觉。
实测样本：拼多多 `pinduoduo://` 仅 4 条且主 scheme 未声明，routes 以
https 活动页为主；抖音 `aweme://` 无 Manifest VIEW 入口、
`snssdk1128://` 被 DeepLinkHandler 按来源吞掉（8 种发法 + 无参对照组
全灭，已证伪）——抖音类只能走 UI 路径，且元素定位用 ids + 文本查找 +
wait_text，**禁用写死坐标**。

**红线类**：支付型 App（如支付宝）只做到清单层——提取可做（routes 可
全量抽出），但 cashier/payment/wallet 类路由永不调用，操控优先级最低。

## 三、实测入库规矩（硬性）

1. **每条要用的深链必须实发一次验落点**：`am start -a VIEW -d "<uri>"`
   后读 ResumedActivity / 当前焦点，确认落到目标 Activity 才算数；
   落到「页面不存在」态也要如实记录（说明路由有效、参数不对）。
2. 结果写进该 App 的 `TEST_LOG.md`，`intents.md` 里对应条目才可从
   「未实测」改成「已验证」。
3. 证伪的发法同样记录并标明不再重试，避免下一个执行者重复踩坑。

## 四、回退梯（深链不可用时按序降级）

1. Intent 深链直达（A 类）
2. UI 树定位：按 ids / 文本找元素再点击（`uiautomator dump` + 文本匹配）
3. wait_text 等待目标文本出现后操作（抗加载时序）
4. 截图/视觉识别（最后兜底，仅验证与定位，不作主通道）

## 五、安全红线

- 支付、收银台、钱包类路由永不调用；购物/外卖下单**只到确认订单页**，
  付款由机主本人完成。
- 滑块/验证码不代过：遇到即跳过本轮并记录，不硬闯触发风控。
- 加固壳 App 在代码层挖不动时不自行脱壳，降级到 UI 路径。
- 提取包只存路由与 id 等结构信息，不含账号、订单等用户数据。

## 六、新 App 接入清单

- [ ] 手机本地提取 6 件套，生成 digest
- [ ] 按 scheme 分布与 Manifest 声明分级（A / B / 红线）
- [ ] 整理 `intents.md`：候选深链 + ids 分组结论
- [ ] 首条候选实发验证，写 `TEST_LOG.md`，更新状态
- [ ] 入库到服务器 `apps/<package>/`，并在本文件分级表里补一行
