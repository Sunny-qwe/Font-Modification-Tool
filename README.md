<div align="center">

<img src="FontStudioApp/Assets.xcassets/AppIcon.appiconset/AppIcon-1024.png" width="128" height="128" alt="Font Studio App Icon" style="border-radius: 28px;" />

# Font Studio · iOS 字体工程工作站

**专为 iOS 15 ~ iOS 26 打造的纯本地离线 TrueType / OpenType（TTF & TTC）物理几何微调与容器转换 App**

[![Build iOS IPA](https://github.com/Sunny-qwe/Font-Modification-Tool/actions/workflows/build-ipa.yml/badge.svg)](https://github.com/Sunny-qwe/Font-Modification-Tool/actions/workflows/build-ipa.yml)
![Version](https://img.shields.io/badge/Version-v3.3.0-007AFF?style=flat-square)
![UI](https://img.shields.io/badge/UI-100%25%20原生%20SwiftUI%20%2B%20CoreText-007AFF?style=flat-square&logo=swift&logoColor=white)
![Platform](https://img.shields.io/badge/iOS-15.0%2B%20%7C%20arm64-1C1C1E?style=flat-square&logo=apple&logoColor=white)
![Offline](https://img.shields.io/badge/Engine-100%25%20本地离线-34C759?style=flat-square)
![Sideload](https://img.shields.io/badge/Install-TrollStore%20%7C%20AltStore%20%7C%20自签-AF52DE?style=flat-square)

[📥 下载最新 IPA](https://github.com/Sunny-qwe/Font-Modification-Tool/actions) · [✨ 核心特性](#-核心亮点) · [🖼️ 效果实拍](#️-实景效果展示) · [📱 安装指南](#-获取与安装-ipa) · [🛠️ 本地构建](#️-自行构建与二次开发)

</div>

---

## ✨ 核心亮点

- **🔒 100% 纯本地离线计算 · 零隐私泄漏**  
  所有字体二进制解析、几何运算与文件重组均在 iPhone 本地沙盒内完成，断网可用、0 流量消耗，绝不向任何第三方服务器上传您的字体文件。
- **📐 真·底层物理轮廓缩放 · 拒绝改 UPM 伪缩放**  
  完整解码 TrueType `glyf` 轮廓点坐标与 `loca` 索引表，真实按比例缩放每个简单字形坐标与复合字形组件偏移量，严格保持 `unitsPerEm`（UPM 1000 / 2048）恒定，同步修正 `hmtx`、`vmtx`、`hhea`、`OS/2`、`head` 并安全清洗 Hinting 微调指令（`fpgm` / `prep`），彻底杜绝替换 iOS 系统字体后基线错位、行高异常或笔画畸变。
- **⚡ 全局字体粗细调节 · 真·法向量笔画膨胀/收缩（True Dilation）**  
  支持全字库（中/英文/符号）与 **iOS 锁屏大时钟（SFUI）** 双向无级粗细调节（`-50 ~ +80`）：按 UPM 自动归一化，沿轮廓切线法向量对外轮廓膨胀/收缩、内孔反向抵消（横竖视觉灰度比 `0.75`），实现饱满自然的物理加粗与纤细减细，告别普通描边导致的粘连与闭孔。
- **🫧 全局字体圆润度调节 · 真·二次贝塞尔倒角圆化（Bézier Corner Rounding）**  
  支持 `0% ~ 100%` 一键将黑体、宋体、苹果系统字体等方正尖角平滑转化为 **SF Rounded / 幼圆软萌风格**！算法自动检测轮廓拐角并插入二次贝塞尔圆弧切点，带邻边安全限幅防自交，并自动更新 `maxp.maxPoints` 保障 iOS CoreText 完美渲染。
- **🚀 36 款苹方超大 TTC 秒级共享表重建**  
  针对包含 36 款子字体、4.8 万+ 字形的 31MB 苹方合集，采用唯一表缓存与 OpenType `shareTables` 字节级去重技术，**不到 1 秒**完成全量缩放且保持紧凑体积（约 29.8 MB）。
- **📂 iOS 原生分片导出 &「文件」App 深度集成**  
  内置 Swift 原生桥接，采用 **1.5 MB 分片流式写入**，导出 30MB+ 大体积 `.ttc` 依然丝滑不闪退；导出完成自动呼出 iOS 原生分享面板（一键「存储到文件」/ AirDrop / Filza / 巨魔），并常驻备份在 `文件 → 我的 iPhone → Font Studio → Exports`。

---

## 🧩 全量八大功能模块（与桌面 Python 版核心全对齐）

| 模块 | 核心能力 | 典型场景 |
| :--- | :--- | :--- |
| **🔄 字体转换与合并（模式 A / C / E）** | 多款 `.ttf` 合并 `.ttc`、单 `.ttf` 封装 `.ttc`、**模式 E 按字体家族智能归类打包并导出 ZIP** | iOS 16/17+ TTC 容器封装、海量字体一键分组归档 |
| **📤 TTC 拆分提取（模式 B / D）** | 解析 `.ttc` 子字体清单，支持单款精准提取或一键全量拆包导出标准 CRC32 `.zip` | 从苹方等合集里单独提取 Regular / Medium / Bold |
| **🔤 字号 · 粗细 · 圆润改造** | `50% ~ 150%` 真轮廓物理缩放 + **全局字体粗细调节 (`-50 ~ +80`)** + **字体圆润度调节 (`0% ~ 100%`)** + 字间距/基线微调 + 软萌圆体/极圆胖嘟嘟/饱满加粗/纤细秀气等一键预设 | 调整系统文字大小、将黑体/苹方改成圆润可爱体或饱满粗体 |
| **🔢 数字深度微调** | 独立识别 `0~9`、全角数字及 `.tnum` 等 120+ 变体，调大小 / 法向量粗细 / **圆润度** / 间距 | 定制 iOS 锁屏大时钟（支持软萌圆体时钟、醒目大粗圆等） |
| **✏️ 单字深度修符 & 图片转字形** | 单字定位、独立缩放/法向量加粗/**尖角圆润化**/偏移/斜体/镜像翻转、**字符轮廓克隆**、**相册图片 Marching Squares + RDP 矢量化写入字形** | 单独修正某个偏旁/符号、把签名或图标做成字体字形 |
| **🔍 深度质量体检** | 计算纯本地 **SHA-256 指纹**、检测关键表健全度、可变轴 `fvar`、Hinting、彩色表与复合字形统计 | 替换系统字体前的兼容性与结构核验 |
| **👁️ 实时排版改色预览** | 免安装动态挂载字体、无级字号调节、自定义文本与 4 种趣味改色预览 | 修改前后即时对比中英混排与锁屏数字效果 |
| **📜 转换历史与技术报告** | 自动追溯每次转换的耗时、字形指标与 SHA-256，一键导出标准 **TXT / JSON 工程报告** | 留存修改记录与交付校验报告 |

---

## 🔬 实测定量精度（与桌面 Python `fontTools` 引擎对齐）

v3.3.0 内置纯 JS `TrueTypeEngine` 已在真实苹果系统字体上与桌面 Python `fontTools` 逐字形回归验证：

| 测试用例 | 字形规模 | 最大坐标偏差 | 输出体积 | 耗时 |
| :--- | :---: | :---: | :---: | :---: |
| `SFUI_100%原版.ttf` → **90% 全局缩放** | 1,516 字形 | **`0` 字体单位** | 324.6 KB | 0.03s |
| `SFUI_100%原版.ttf` → **锁屏数字推荐 (`90% / +35粗 / +20距`)** | 125 款数字 | **≤ `1` 单位** | 328.3 KB | 0.01s |
| `PingFang_100%原版.ttc`（36 款合集）→ **90% 全局缩放** | 48,153 字形 | **`0` 字体单位** | 29.84 MB | 0.86s |

---

## 🖼️ 实景效果展示

<details open>
<summary><b>点击展开 / 收起高清渲染对比图（App 内同样内置全屏预览）</b></summary>

<br>

| 全字号全景排版对比（70% ~ 100%） | iOS 锁屏大时钟渲染对比 |
| :---: | :---: |
| <img src="FontStudioApp/PreviewImages/01_全字号全景排版对比总览图.png" width="420" alt="全字号全景排版对比总览图" /> | <img src="FontStudioApp/PreviewImages/02_iOS锁屏大时钟各字号真实渲染效果图.png" width="420" alt="iOS锁屏大时钟各字号真实渲染效果图" /> |

<p align="center">
  <b>系统菜单与微信聊天排版实景效果</b><br><br>
  <img src="FontStudioApp/PreviewImages/03_系统菜单与微信聊天排版实景效果图.png" width="680" alt="系统菜单与微信聊天排版实景效果图" />
</p>

</details>

---

## 📱 获取与安装 IPA

### 第一步：下载编译好的 `.ipa`
1. 打开本仓库顶部的 **[Actions](https://github.com/Sunny-qwe/Font-Modification-Tool/actions)** 页面；
2. 点击最新一次状态为绿色的 **Build FontStudio iOS IPA** 构建记录；
3. 滑动到页面底部的 **Artifacts** 区域，点击 **`FontStudio-v3.3.0-iOS-IPA`** 下载并解压，即可获得 **`FontStudio-v3.3.0-iOS.ipa`**（仅约 3.6 MB）。

### 第二步：安装到 iPhone（任选一种）
- **巨魔商店（TrollStore · 强烈推荐）**：将 `.ipa` 直接分享到 TrollStore 安装，永久有效不掉签。
- **AltStore / SideStore**：使用个人免费 Apple ID 在手机端直接导入自签安装。
- **Sideloadly / 爱思助手**：电脑连接 iPhone，拖入 `.ipa` 输入 Apple ID 一键自签。
- **轻松签（ESign）/ 全能签 / 魔力签**：导入个人或企业证书直接签名安装。

> **💡 黄金字体搭配建议**：将中文字体（如 `PingFang.ttc`）缩放至 **90%**，将英文字体与锁屏数字（`SFUI.ttf`）使用数字微调 **「🍎 苹果锁屏推荐（90% + 粗细+35 + 间距+20）」**，即可在系统界面、微信聊天与锁屏大时钟上获得精致协调的原生观感。

---

## 🛠️ 自行构建与二次开发

### 仓库结构
```text
FontStudio_iOS_IPA/
├── .github/workflows/
│   └── build-ipa.yml                  # GitHub Actions macOS 自动编译并打包 IPA
├── FontStudioApp/
│   ├── FontStudioApp.swift            # 100% 原生 SwiftUI App 入口
│   ├── Core/
│   │   ├── JSEngineBridge.swift       # JavaScriptCore 零拷贝二进制引擎桥接
│   │   ├── FontStudioStore.swift      # CoreText 渲染、历史报告与「文件」导出管理
│   │   └── NativeHelpers.swift        # 原生文件/相册选择器、CoreGraphics 掩码、触感反馈
│   ├── Views/
│   │   ├── MainTabView.swift          # 原生 5-Tab 底部导航与全局工具栏
│   │   ├── ConvertSplitView.swift     # 容器工作台（模式 A/C/E 合并归类 + TTC 拆分）
│   │   ├── ScaleView.swift            # 字号物理缩放 + 全局粗细 + 贝塞尔圆润改造 & 对比
│   │   ├── DigitView.swift            # 锁屏时钟数字法向量膨胀工坊
│   │   ├── GlyphStudioView.swift      # 单字深度修符 + 图片转字形 + 轮廓克隆
│   │   ├── InspectPreviewView.swift   # SHA-256 深度体检 + CoreText 实时改色预览
│   │   └── ReportsAndSettingsViews.swift # 历史报告 TXT/JSON 导出与文件管理
│   ├── Engine/
│   │   └── tt_engine.js               # 与 Python fontTools 0 误差对齐的核心引擎
│   ├── PreviewImages/                 # 3 张高清字号对比参考图
│   ├── Assets.xcassets/               # 1024×1024 浅色琉璃贝塞尔 App 图标
│   └── Info.plist                     # 文件共享、文档打开与权限配置
├── project.yml                        # XcodeGen 工程描述文件（iOS 15.0+）
└── iOS打包与自签安装指南.md            # 详细云打包与自签教程
```

### 云端自动打包（无需 Mac）
Fork 本仓库后，在仓库 **Actions** 页面点击 **Run workflow**（或推送任意代码到 `main` 分支），GitHub 免费 macOS 构建机将在约 1 分钟内自动编译出最新 `.ipa`。

### Mac 本地编译（Xcode 15+）
```bash
brew install xcodegen
xcodegen generate
open FontStudio.xcodeproj
```

---

<div align="center">

Made with ❤️ for iOS Typography Enthusiasts · **Font Studio v3.3.0**

</div>
