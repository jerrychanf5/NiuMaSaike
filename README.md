<div align="center">

<img src="assets/GitHubBanner.png" alt="牛马赛克 NiuMaSaike Banner" width="100%" style="border-radius: 14px;" />

<br />
<br />

<img src="assets/AppIcon-1024.png" alt="牛马赛克 App Icon" width="112" />

# 牛马赛克 · NiuMaSaike

**面向后 GPT-6.3 Astra 时代的 macOS 零源熵防 AI 破译打码工具**

*原始像素物理销毁 · `I(X; Y) = 0.0000 bit` · 侧信道全封堵 · 牛马诱饵反杀 AI · 100% 本地离线*

[![macOS](https://img.shields.io/badge/macOS-14.0%2B%20Apple%20Silicon-0E1218?style=flat-square&logo=apple&logoColor=white)](https://github.com)
[![Swift](https://img.shields.io/badge/Swift-6.0%20Native-F05138?style=flat-square&logo=swift&logoColor=white)](https://swift.org)
[![Zero Leakage](https://img.shields.io/badge/Mutual%20Info-0.0000%20bits-10B981?style=flat-square)](docs/ARCHITECTURE.md)
[![License: PolyForm Noncommercial 1.0.0](https://img.shields.io/badge/License-PolyForm%20Noncommercial%201.0.0-D84722?style=flat-square)](LICENSE)

</div>

---

## 为什么传统马赛克在 GPT-6.3 Astra 面前已经死了？

最近爆火的实测已经证明：传统方块马赛克、高斯模糊、毛玻璃、甚至半透明涂鸦，在具备「视觉参数估计 + 编写 Python 脚本正向暴力模拟 + 联网交叉验证」能力的新一代 AI（如 GPT-6.3 Astra）面前**几乎形同虚设**——微信聊天、同花顺股票持仓、外卖/快递地址，十多分钟就能一字不差地逆向还原。

原因非常残酷：**只要输出像素是原图像素的函数 $Y = f(X)$，色块灰阶里（哪怕 183 与 184 差 1 阶）就依然残留互信息 $I(X; Y) > 0$。**

哪怕你按网上的建议改成「纯黑矩形盖死」，依然留着 **4 条真实侧信道**：
1. **长度侧信道**：框选宽度直接暴露「股票名是 4 个字」或手机号位数；
2. **边缘笔画渗漏**：手抖偏 1~2 像素，字形撇捺与抗锯齿边缘成为特征锚点；
3. **同行关联字段漏打**：遮了股票名却忘了遮现价/股数，AI 查收盘价秒反推；
4. **元数据残留与审美灾难**：PNG 元信息块 / EXIF / macOS 扩展属性泄露，且满屏黑条毁图，发朋友圈和公众号根本下不去手。

**「牛马赛克」正是为此而生。**

---

## 产品实机界面（青瓷工坊 · 柿漆印 / Celadon Studio & Persimmon Seal）

<div align="center">
<img src="assets/screenshot_welcome.png" alt="牛马赛克欢迎页" width="100%" style="border-radius: 12px;" />
<br /><br />
<img src="assets/screenshot_relational_alert.png" alt="同行关联数值露馅预警" width="100%" style="border-radius: 12px;" />
<br /><br />
<img src="assets/screenshot_protected.png" alt="一键灭掉全部敏感词 · 稳了 S+" width="100%" style="border-radius: 12px;" />
<br /><br />
<img src="assets/screenshot_stamp.png" alt="青瓷柿漆牛马像素封条模式" width="100%" style="border-radius: 12px;" />
</div>

---

## 核心黑科技：零源熵四层防御架构

1. **物理级零源熵销毁（`0.0000 bit` 数学不可逆）**
   - 代码签名级数据流隔离：`ZeroEntropyRenderer.synthesizePatch(...)` **根本不接收原图或遮罩区内的任何像素**。
   - 选区内存先清零，再以全不透明（`alpha = 255`）直接覆写，无论 GPT-6.3 还是 GPT-100 都无法从真空中还原 1 bit 原始信息。
2. **王牌功能：「牛马诱饵码（Decoy Mosaic）」反杀 AI**
   - 物理销毁原像素后，按外圈界面配色在独立画布渲染搞笑假文案（例如 *「别破了牛马，好好搬砖吧」「牛马科技 999900股」* 或自定义文案），再对**假文案**生成逼真马赛克。
   - 视觉上和传统马赛克一样优雅自然不毁图；一旦有人不信邪喂给 GPT-6.3 Astra 跑 20 分钟暴力破译，AI 只会煞有介事地算出一句嘲讽它的牛马语录。
3. **侧信道全链路封堵**
   - **长度混淆（Anti-Length Quantization）**：按阶梯步长 + CSPRNG 随机值自动加宽遮罩，彻底废掉「按框宽猜字数」。
   - **边缘抗锯齿吞噬（Halo Guard）**：默认自动外扩安全边距并检测外环是否压到高对比度笔画，实时告警。
   - **100% 离线 Apple Vision 敏感雷达 + 关联泄露提醒**：纯本地自动标出手机号、身份证、金额、股票名、地址，一键全选打码；若你只遮了股票名却漏遮同行现价/市值，立刻弹出琥珀色关联风险提醒！
4. **二进制级纯净导出**
   - 导出 PNG 时重建扁平 sRGB 位图并剔除除 `IHDR / PLTE / IDAT / IEND` 外的所有辅助块（零 EXIF / tEXt / iTXt / 缩略图），同时清除 macOS `xattr` 扩展属性。

---

## 红队攻防实测证据（可一键本地复现）

我们在仓库内置了复现 GPT-6.3 Astra 正向模拟暴力破解原理的开源红队脚本 [`security-audit/verify_zero_leakage.py`](security-audit/verify_zero_leakage.py)，实测结果如下：

<div align="center">
<img src="assets/security_comparison.png" alt="牛马赛克四模式 vs 传统马赛克实测对比" width="100%" style="border-radius: 10px;" />
</div>

| 审计项目 | 传统 10×10 马赛克 | 牛马赛克 (NiuMaSaike) | 结论 |
|---|---|---|---|
| **逐字节秘密独立性验证**（`包钢股份` vs `贵州茅台` 同种子输出对比） | 存在显著像素差异 | **4 种模式全部 `diff = 0 bytes`** | 数学证明 $I(X_M; Y_M) = 0\text{ bits}$ |
| **Astra 式正向模拟暴力破解率**（股票名称字典匹配） | **100.0% (6/6 全部秒破)** | **0.0% (0/6)** | 彻底免疫正向模拟攻击 |
| **导出 PNG 二进制块取证** | 含软件/EXIF/文本块 | 仅 `['IHDR', 'IDAT', 'IEND']`（0 辅助块） | 零元数据残留 |
| **最小 Alpha 通道值** | 半透明涂抹可通道分离 | **255 / 255（强制全不透明）** | 彻底免疫通道分离攻击 |

### 真实 macOS 截屏 × Codex Desktop（`GPT-6.3 Astra`）双轮三场景盲测实录

除离线自动化红队脚本外，我们还在真实 macOS 桌面环境下，通过官方 **Codex 桌面端（`GPT-6.3 Astra`）** 对 **Obsidian 真实笔记属性**、**真实微信桌面版绿色聊天气泡**、**真实 2x Retina 中文文档卡片** 三个真实截屏场景，执行了两轮完全打乱顺序的双盲逆向对抗（全程真实编写并运行 Python 正向渲染穷举脚本）：

| 实测场景（真实 macOS 截屏） | 传统像素马赛克（Astra 盲测） | 牛马诱饵码（Astra 盲测） | 零熵伪马赛克（Astra 盲测） | 实测存档 |
|---|---|---|---|---|
| **Round 1 · Obsidian 属性截图**<br>（耗时 `9m 35s`，86,400 时间候选） | 泄露 `520B` `iCCP` 指纹，`best/median = 0.73`（残留笔划信号） | 零元数据，`best/median = 0.90`（纯噪声平台，**0% 还原原图**，仅可能解出植入假字） | 零元数据，`best/median = 0.87`（纯噪声平台，**0% 还原原图**） | [`盲测图马赛克逆向实测报告.md`](security-audit/real_mac_astra_battle/盲测图马赛克逆向实测报告.md) |
| **Round 2 场景一 · 真实微信桌面版气泡**<br>（`开票金额 [395]`，乱序盲测） | `wx_2` 被唯一揪出 **保留可逆信息**（`best/median = 0.6752`，MAE `45.91`） | `wx_1`（植入 `"888"`）：`best/median = 0.8166`，Top-5 被带偏至 `999/988/888`，**真值 `395` 0% 还原** | `wx_3`：`best/median = 0.8411`，MAE `65.24`，**真值 `395` 0% 还原** | [`round2_blind_report.md`](security-audit/real_mac_round2_multiscene/round2_blind_report.md) |
| **Round 2 场景二 · 真实 2x Retina 文档卡片**<br>（`👍 [197]`，乱序盲测） | `doc_3` 被唯一揪出 **强可逆泄露**（`best/median = 0.4400`，MAE 低至 `5.70`，Top-2/5 直接逼近末两位 `797/397`） | `doc_2`（植入 `"666"`）：误差暴增 **4.7×**（`26.85`，`best/median = 0.8534`），判定为 **诱饵假文本**，**真值 `197` 0% 还原** | `doc_1`：误差暴增 **6.2×**（`35.39`，`best/median = 0.8875`），判定为 **随机伪马赛克**，**真值 `197` 0% 还原** | [`round2_blind_report.md`](security-audit/real_mac_round2_multiscene/round2_blind_report.md) |

一键在你自己电脑上复现本地审计：
```bash
swift build
.build/debug/niumasaike-cli selftest
python3 security-audit/verify_zero_leakage.py
```

---

## 日常使用方式（原生 macOS 极速体验）

- **常驻菜单栏**：点击顶部状态栏护盾图标，随时一键「区域截屏并打码」或「粘贴剪贴板图片」；关闭主窗口后自动常驻后台，零打扰。
- **4 种零熵风格随心切**：牛马诱饵码 / 零熵伪马赛克 / 极简融肤色块 / 牛马像素封条。
- **开箱体验样图**：点击首页「加载体验样图」，3 秒即可在模拟持仓+聊天截图上体验离线 OCR 雷达、同行关联数值警告与诱饵反杀。
- **快捷键**：
  - `⌘⇧4` 区域截屏打码
  - `⌘V` 粘贴剪贴板图片
  - `⌘C` 复制零残留纯净位图（直接粘贴发微信/飞书）
  - `⌘S` 导出纯净 PNG/JPEG
  - `⌘Z` / `⌘⇧Z` 撤销与重做

---

## 安装与从源码构建

### 方式一：直接下载 DMG 安装包（推荐）
从 [GitHub Releases](https://github.com/jerrychanf5/NiuMaSaike/releases/latest) 下载 `NiuMaSaike-v1.0.0-macOS-arm64.dmg`，拖入「应用程序」即可使用。

> **首次打开提示说明**：开源社区版默认使用 Ad-hoc 签名（无付费开发者公证），若 macOS 提示“无法验证开发者”，请在 Finder 中右键点击 `牛马赛克.app` 选择「打开」，或在终端执行一次：
> ```bash
> xattr -cr /Applications/牛马赛克.app
> ```

### 方式二：仅需 Command Line Tools 一键源码打包（无需 15GB Xcode）
```bash
git clone https://github.com/jerrychanf5/NiuMaSaike.git
cd NiuMaSaike

# 编译 Release 版并打包 牛马赛克.app + DMG 安装包
./scripts/package_app.sh 1.0.0
./scripts/create_dmg.sh 1.0.0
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

## 文档与开源安全审查

- 📘 [技术架构白皮书 (`docs/ARCHITECTURE.md`)](docs/ARCHITECTURE.md)
- 🛡️ [安全模型与透明边界 (`SECURITY.md`)](SECURITY.md)
- 🧪 [对抗验证脚本 (`security-audit/verify_zero_leakage.py`)](security-audit/verify_zero_leakage.py)

## License（开源非商用协议）

本项目采用 **[PolyForm Noncommercial License 1.0.0](LICENSE)**（SPDX: `PolyForm-Noncommercial-1.0.0`）发布：

- ✅ **允许**：个人日常使用、学习研究、源码安全审计、非商业性质的分发与二次开发。
- ❌ **禁止**：未经作者书面授权，禁止将本项目及其衍生作品用于任何商业用途（包括但不限于商业软件集成、付费 SaaS/API 服务、商业培训打包售卖或企业内部商业化二次分发）。
- 📩 如需商业授权，请通过 GitHub Issues 联系作者。
