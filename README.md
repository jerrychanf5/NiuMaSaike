<p align="center">
  <img src="assets/GitHubBanner.png" alt="牛马赛克 NiuMaSaike" width="100%" />
</p>

<h1 align="center">牛马赛克 · NiuMaSaike</h1>

<p align="center">
  <strong>专为 AI 破译时代打造的 macOS 原生零源熵防窥打码工具</strong><br/>
  物理抹除原像素 · 全屏原位悬浮涂码 · 100% 本地离线 · 免费供个人非商用下载
</p>

<p align="center">
  <a href="https://github.com/jerrychanf5/NiuMaSaike/releases/latest">
    <img src="https://img.shields.io/badge/下载_macOS_安装包-v1.3.0_DMG_(5.4MB)-D84722?style=for-the-badge&logo=apple&logoColor=white" alt="Download v1.3.0 DMG" />
  </a>
  <a href="https://github.com/jerrychanf5/NiuMaSaike/issues">
    <img src="https://img.shields.io/badge/提建议_/_报_Bug-GitHub_Issues-168665?style=for-the-badge" alt="GitHub Issues" />
  </a>
  <img src="https://img.shields.io/badge/平台-macOS_14+_Apple_Silicon-1C2D28?style=for-the-badge" alt="macOS 14+ Apple Silicon" />
</p>

---

## 为什么要做「牛马赛克」？

传统的像素化马赛克和高斯模糊，本质上只是把原图文字**揉糊**——输出色块依然是原始像素的确定性函数。新一代多模态推理模型（如 `GPT-6.3 Astra`）只需做正向渲染穷举，几分钟内就能把微信聊天里的金额、手机号、快递地址一字不差地还原出来。

**牛马赛克**从根源切断这条攻击链：**先将选区原始像素物理清零，再在完全隔离的空白画布上覆写全新像素**，让 AI 面对 `0.0000 bit` 残余信息彻底束手无策；同时把「截屏 → 打码 → 发微信」打磨成比系统截图更顺手的原生 Mac 体验。

---

## 快速下载安装（macOS Apple Silicon）

👉 前往 **[Releases 最新版本页面](https://github.com/jerrychanf5/NiuMaSaike/releases/latest)** 下载 **`NiuMaSaike-v1.3.0-macOS-arm64.dmg`**（仅 `5.4 MB`，纯原生 Swift 构建，无需任何运行库）。

1. 双击 `.dmg` 镜像，将 **「牛马赛克.app」** 拖入 `Applications`（应用程序）文件夹；
2. **首次打开提示**：由于目前为个人免费分发版（未购买商业公证证书），首次双击若提示“无法验证开发者”，请在访达中**右键点击「牛马赛克.app」→ 选择「打开」**，或在终端执行一次：
   ```bash
   xattr -cr /Applications/牛马赛克.app
   ```
3. **开启全屏原位截屏**：首次按下全局快捷键 **`⌥⇧A`** 时，按引导在「系统设置 → 隐私与安全性 → 屏幕录制」中勾选「牛马赛克」并重开一次 App，即可永久解锁全屏原位悬浮涂码。

---

## v1.3.0 核心亮点

### 1. 两条顺手路径：随时快捷键截屏直出 & 拖图一键全灭
- **玩法一 · 全局快捷键原位截屏打码（默认 `⌥⇧A`，支持一键自定义）**
  - 在微信、浏览器、飞书、Obsidian 任意界面按下 **`⌥⇧A`**（可在菜单栏或欢迎页一键录入你最顺手的组合键或 `F1–F12`，自动检测系统冲突）；
  - 屏幕原地定格铺开青瓷蒙版，拖动框选后**自带 8 点边角微调手柄与方向键微移**（调完框已涂的马赛克也不会丢）；
  - 选区下方原地弹出悬浮打码栏：直接在框里一划涂码、点 **`🪄 智能码`** 自动抹除敏感词、点 **`精细编辑`** 进入完整主窗口，或按 **`Enter` / `⌘C`** 瞬间复制零残留防窥图并自动切回刚才的微信窗口，直接 `⌘V` 发送！
- **玩法二 · 拖图 / `⌘V` 粘贴 + 离线敏感雷达一键全灭**
  - 把微信聊天、快递单、文档截图拖进窗口或 `⌘V` 粘贴，内置 **100% 本地离线 Apple Vision 敏感雷达** 1 秒自动揪出手机号、邮箱、金额、地址、身份证，点一下「一键灭掉全部敏感词」全部归零。

<p align="center">
  <img src="assets/screenshot_relational_alert.png" width="49%" alt="离线敏感雷达自动标出敏感词" />
  <img src="assets/screenshot_protected.png" width="49%" alt="一键全灭 稳了S+" />
</p>

### 2. 零源熵防 AI 破译 + 4 种高颜值风格
- **物理清空原像素**：合成阶段不接触原图内部任何像素，原图互信息严格为 `0.0000 bit`；
- **右偏随机加宽防猜字**：自动向右空白处微调遮挡宽度，废掉 AI 字数推理，同时绝不误伤左侧正常文字；
- **纯净导出剥离隐藏信息**：复制与导出时自动重建纯位图，彻底剥光 EXIF、拍摄时间、定位与显示器 `iCCP` 指纹；
- **4 种零熵风格随心切**：
  - **王牌「牛马诱饵码」**：擦掉真信息后塞进融肤假像素（如 *「别扒了 AI，歇会儿吧你」*），AI 苦算二十分钟只解出隔屏嘲讽；
  - **零熵伪马赛克**：纯加密随机纹理，自然低调；
  - **极简纯色**：精准采样外圈界面底色，无缝隐形；
  - **牛马像素封条**：青瓷柿漆封条印记，安全与颜值兼得。

<p align="center">
  <img src="assets/screenshot_stamp.png" width="88%" alt="青瓷柿漆牛马像素封条" />
</p>
- **v1.3.0 安全与性能全面加固**：相邻多遮罩严格零串色隔离、PNG/JPEG 双格式全量剥离隐藏元数据段、5K/6K 高分屏后台异步流畅重绘、EXIF 旋转截图自动摆正与全链路防错加固。

### 3. 真实 Codex（`GPT-6.3 Astra`）双盲实测战绩

我们使用真实 macOS 截图（Obsidian 笔记、微信桌面版绿色聊天气泡、2x Retina 中文文档），打乱文件名交给本机 **Codex（`GPT-6.3 Astra`）** 编写正向穷举脚本进行双盲攻防：

| 真实截屏场景 | 传统马赛克 | 牛马赛克（诱饵码 / 零熵伪码） |
|---|---|---|
| **真实微信绿色气泡**（开票金额） | AI 唯一锁出可逆结构（误差比 `0.6752`） | **原值 0% 还原**，诱饵图成功将 AI 拐向假字 |
| **2x Retina 中文文档**（数字标签） | 强泄露（误差比 `0.4400`，直逼末两位） | **误差暴增 4.7×～6.2×，原值 0% 还原**，被 AI 亲口判为不可逆 |
| **Obsidian 属性截图**（苦算 9m35s） | 泄露 `520B` 显示器 `iCCP` 指纹与笔划信号 | **0 元数据 · 0% 还原原图** |

<p align="center">
  <img src="assets/codex_astra_round2_proof.png" width="82%" alt="Codex GPT-6.3 Astra 双盲实测结果" />
</p>

---

## 反馈建议与开源计划

本仓库当前定位为 **「免费安装包发布 + 问题反馈与需求共创」**：
- **欢迎提 Issue**：如果你在使用中遇到任何 Bug、兼容性问题，或者希望新增功能（例如自定义打码样式、更多快捷键、更多导出格式等），欢迎直接点击 **[New Issue](https://github.com/jerrychanf5/NiuMaSaike/issues/new/choose)** 告诉我们；
- **关于开源计划**：当前阶段暂不公开源代码，我们希望先结合大家的真实反馈把核心体验打磨得足够稳定、顺手；待产品趋于完善后，会择机开放源代码，与社区一起共建更多自定义扩展与生态接入。

---

## 许可说明

本软件目前面向个人用户**免费下载使用（仅限个人非商业用途）**，详见 [LICENSE](LICENSE)。未经作者书面授权，禁止用于任何商业用途、收费分发或逆向反编译。
