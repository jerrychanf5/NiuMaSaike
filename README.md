<p align="center">
  <img src="assets/GitHubBanner.png" alt="牛马赛克 NiuMaSaike" width="100%" />
</p>

<h1 align="center">牛马赛克 · NiuMaSaike</h1>

<p align="center">
  <strong>面向 AI 破译时代的 macOS 原生零源熵防窥打码工具</strong><br/>
  物理销毁原像素 · <code>I(X; Y) = 0.0000 bit</code> · 全屏原位悬浮涂码 · 牛马诱饵反杀 AI · 100% 本地离线 · 完整开源
</p>

<p align="center">
  <a href="https://github.com/jerrychanf5/NiuMaSaike/releases/latest">
    <img src="https://img.shields.io/badge/下载_macOS_安装包-v1.3.0_DMG_(5.4MB)-D84722?style=for-the-badge&logo=apple&logoColor=white" alt="Download v1.3.0 DMG" />
  </a>
  <a href="LICENSE">
    <img src="https://img.shields.io/badge/License-MIT-10B981?style=for-the-badge" alt="MIT License" />
  </a>
  <a href="https://github.com/jerrychanf5/NiuMaSaike/issues">
    <img src="https://img.shields.io/badge/提建议_/_报_Bug-GitHub_Issues-168665?style=for-the-badge" alt="GitHub Issues" />
  </a>
  <img src="https://img.shields.io/badge/Swift-6.0_Native-F05138?style=for-the-badge&logo=swift&logoColor=white" alt="Swift 6.0 Native" />
  <img src="https://img.shields.io/badge/平台-macOS_14+_Apple_Silicon-1C2D28?style=for-the-badge" alt="macOS 14+ Apple Silicon" />
</p>

---

## 为什么传统马赛克在 AI 面前已经死了？

传统的像素化马赛克和高斯模糊，本质上只是把原图文字**揉糊**——只要输出像素仍是原图像素的函数 $Y = f(X)$，色块灰阶里就残留互信息 $I(X; Y) > 0$。具备「视觉参数估计 + 编写 Python 正向模拟穷举」能力的新一代多模态推理模型（如 `GPT-6.3 Astra`），几分钟内就能把微信聊天里的金额、手机号、快递地址一字不差地还原出来。

哪怕改成纯黑矩形盖死，依然留着 **4 条真实侧信道**：
1. **长度侧信道**：框选宽度直接暴露字数或手机号位数；
2. **边缘笔画渗漏**：手抖偏 1~2 像素，字形撇捺与抗锯齿边缘成为特征锚点；
3. **同行关联字段漏打**：遮了股票名却忘了遮现价/股数，AI 查收盘价秒反推；
4. **元数据残留与审美灾难**：PNG 元信息块 / EXIF / `iCCP` 指纹 / macOS `xattr` 泄露，且满屏黑条毁图。

**「牛马赛克」从根源切断这条攻击链**：先将选区原始像素物理清零，再在完全隔离的画布上覆写全新像素，让 AI 面对 `0.0000 bit` 残余信息彻底束手无策；同时把「截屏 → 打码 → 发微信」打磨成比系统截图更顺手的原生 Mac 体验。

---

## 快速安装（DMG 直装 或 源码编译）

### 方式一：直接下载 DMG 安装包（推荐，macOS Apple Silicon）

👉 前往 **[Releases 最新版本页面](https://github.com/jerrychanf5/NiuMaSaike/releases/latest)** 下载 **`NiuMaSaike-v1.3.0-macOS-arm64.dmg`**（约 `5.4 MB`，纯原生 Swift 构建，无需任何运行库）。

1. 双击 `.dmg` 镜像，将 **「牛马赛克.app」** 拖入 `Applications`（应用程序）文件夹；
2. **首次打开提示**：开源版默认使用 Ad-hoc 签名（无付费开发者公证），首次双击若提示“无法验证开发者”，请在访达中**右键点击「牛马赛克.app」→ 选择「打开」**，或在终端执行一次：
   ```bash
   xattr -cr /Applications/牛马赛克.app
   ```
3. **开启全屏原位截屏**：首次按下全局快捷键 **`⌥⇧A`** 时，按引导在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选「牛马赛克」并重开一次 App，即可永久解锁全屏原位悬浮涂码。

### 方式二：仅需 Command Line Tools 一键源码构建（无需 15GB Xcode）

```bash
git clone https://github.com/jerrychanf5/NiuMaSaike.git
cd NiuMaSaike

# 编译并运行内置 33 项安全对抗自测
swift build
.build/debug/niumasaike-cli selftest

# 编译 Release 版并打包 牛马赛克.app + DMG 安装包
./scripts/package_app.sh 1.3.0
./scripts/create_dmg.sh 1.3.0
```

### 方式三：命令行无头模式（`niumasaike-cli`）

```bash
# 对指定区域执行牛马诱饵打码并输出 JSON 安全审计报告
.build/release/niumasaike-cli redact \
  --input demo.png \
  --output safe.png \
  --rect 72,34,134,46 \
  --style decoy_mosaic \
  --decoy "别破了牛马，好好搬砖吧" \
  --audit-json audit.json

# 本地离线 Apple Vision 敏感文本扫描
.build/release/niumasaike-cli scan --input demo.png --json
```

---

## v1.3.0 核心亮点

### 1. 两条顺手路径：随时快捷键截屏直出 & 拖图一键全灭
- **玩法一 · 全局快捷键原位截屏打码（默认 `⌥⇧A`，支持一键自定义）**
  - 在微信、浏览器、飞书、Obsidian 任意界面按下 **`⌥⇧A`**（可在菜单栏或欢迎页一键录入你最顺手的组合键或 `F1–F12`，自动检测系统冲突）；
  - 屏幕原地定格铺开青瓷蒙版，拖动框选后**自带 8 点边角微调手柄与方向键微移**（调完框已涂的马赛克也不会丢）；
  - 选区下方原地弹出悬浮打码栏：直接在框里一划涂码、点 **`🪄 智能码`** 自动抹除敏感词、点 **`精细编辑`** 进入完整主窗口，或按 **`Enter` / `⌘C`** 瞬间复制零残留防窥图并自动切回刚才的窗口，直接 `⌘V` 发送！
- **玩法二 · 拖图 / `⌘V` 粘贴 + 离线敏感雷达一键全灭**
  - 把微信聊天、快递单、文档截图拖进窗口或 `⌘V` 粘贴，内置 **100% 本地离线 Apple Vision 敏感雷达** 自动标出手机号、邮箱、金额、地址、身份证，点一下「一键灭掉全部敏感词」全部归零；
  - 若只遮了股票名却漏遮同行现价/市值，立即弹出琥珀色关联泄露提醒；
  - 主编辑窗口按 **`⌘⇧C`** 复制防窥图（把标准 `⌘C / ⌘V` 完整留给右侧自定义诱饵文字输入框），自带未导出防丢稿二次确认与 5K/6K 大图后台异步流畅重绘。

<p align="center">
  <img src="assets/screenshot_relational_alert.png" width="49%" alt="离线敏感雷达自动标出敏感词" />
  <img src="assets/screenshot_protected.png" width="49%" alt="一键全灭 稳了S+" />
</p>

### 2. 零源熵四层防御 + 4 种高颜值风格
- **物理清空原像素**：代码签名级数据流隔离，`ZeroEntropyRenderer.synthesizePatch(...)` 不接收原图或遮罩区内的任何像素，原图互信息严格为 `0.0000 bit`；
- **右偏随机加宽防猜字**：按阶梯步长 + CSPRNG 随机值自动向右微调遮挡宽度，废掉 AI 字数推理，同时绝不误伤左侧正常文字；
- **纯净导出剥离隐藏信息**：复制与导出时自动重建扁平 sRGB 位图，彻底剥光 PNG 辅助块、JPEG `APP0..APP15 / COM` 段、EXIF、显示器 `iCCP` 指纹与 macOS `xattr`；
- **4 种零熵风格随心切**：
  - **王牌「牛马诱饵码」**：擦掉真信息后塞进融肤假像素（如 *「别扒了 AI，歇会儿吧你」*），AI 苦算二十分钟只解出隔屏嘲讽；
  - **零熵伪马赛克**：纯加密随机纹理，自然低调；
  - **极简纯色**：精准采样外圈界面底色，无缝隐形；
  - **牛马像素封条**：青瓷柿漆封条印记，安全与颜值兼得。

<p align="center">
  <img src="assets/screenshot_stamp.png" width="88%" alt="青瓷柿漆牛马像素封条" />
</p>

### 3. 真实 Codex（`GPT-6.3 Astra`）双盲实测战绩

除仓库内置的可一键复现离线红队脚本 [`security-audit/verify_zero_leakage.py`](security-audit/verify_zero_leakage.py) 外，我们还在真实 macOS 截图（Obsidian 笔记、微信桌面版绿色聊天气泡、2x Retina 中文文档）上，打乱文件名交给本机 **Codex（`GPT-6.3 Astra`）** 编写正向穷举脚本进行双盲攻防：

| 真实截屏场景 | 传统马赛克 | 牛马赛克（诱饵码 / 零熵伪码） | 实测存档 |
|---|---|---|---|
| **真实微信绿色气泡**（开票金额） | AI 唯一锁出可逆结构（误差比 `0.6752`） | **原值 0% 还原**，诱饵图成功将 AI 拐向假字 | [`round2_blind_report.md`](security-audit/real_mac_round2_multiscene/round2_blind_report.md) |
| **2x Retina 中文文档**（数字标签） | 强泄露（误差比 `0.4400`，直逼末两位） | **误差暴增 4.7×～6.2×，原值 0% 还原**，被 AI 亲口判为不可逆 | [`round2_blind_report.md`](security-audit/real_mac_round2_multiscene/round2_blind_report.md) |
| **Obsidian 属性截图**（苦算 9m35s） | 泄露 `520B` 显示器 `iCCP` 指纹与笔划信号 | **0 元数据 · 0% 还原原图** | [`盲测图马赛克逆向实测报告.md`](security-audit/real_mac_astra_battle/盲测图马赛克逆向实测报告.md) |

<p align="center">
  <img src="assets/codex_astra_round2_proof.png" width="82%" alt="Codex GPT-6.3 Astra 双盲实测结果" />
</p>

### 4. v1.3.0 全仓代码红队审计与安全加固（40 / 40 全闭环）

在发布 `v1.3.0` 前，我们将全套源码交由 **Codex（`GPT-6.3 Astra`）** 进行了全仓安全与工程审计，检出的 **40 项问题（3 P0 + 16 P1 + 14 P2 + 7 P3）已全部修复闭环**，通过 **33 / 33 项对抗自测**：

- **相邻多遮罩零串色隔离**：多处马赛克紧挨排布时，外圈采色严格排除所有相邻秘密选区；
- **PNG / JPEG 双格式纯净落盘**：完整剥离 PNG 辅助块与 JPEG `APP0..APP15 / COM` 元数据段、拦截尾随字节与符号链接攻击、清除扩展属性并采用原子落盘；
- **实测级防窥体检与流畅体验**：右侧防窥面板实时核算互信息与导出字节复验；5K/6K 高分屏后台异步重绘不卡顿，EXIF 旋转截图自动摆正。

---

## 文档与开源安全审查

- 📘 [技术架构白皮书 (`docs/ARCHITECTURE.md`)](docs/ARCHITECTURE.md)
- 🎨 [界面设计规范 (`docs/DESIGN_SYSTEM.md`)](docs/DESIGN_SYSTEM.md)
- 🛡️ [安全模型与透明边界 (`SECURITY.md`)](SECURITY.md)
- 🧪 [对抗验证脚本 (`security-audit/verify_zero_leakage.py`)](security-audit/verify_zero_leakage.py)

---

## 社区与致谢

本项目已完整开源，感谢 **[LINUX DO](https://linux.do)** 社区的开源氛围、技术交流与佬友们的支持！

欢迎提交 Issue 或 Pull Request 一起完善更多打码样式、快捷键与安全检测规则。

---

## License

本项目采用 **[MIT License](LICENSE)** 开源发布，可自由使用、修改与分发。
