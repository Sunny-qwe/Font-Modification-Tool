# Font Studio iOS IPA 云打包与自签安装指南

本工程是 **Font Studio v3.3.0 纯原生离线版** 的 iOS（100% 原生 SwiftUI + CoreText + JavaScriptCore）工程，具备以下原生特性：

- **100% 离线运行**：内置完整字体二进制解析与编辑引擎（TTF↔TTC 转换合并、TTC 拆分/ZIP 导出、实际 `glyf` 物理轮廓缩放、**全局字体粗细调节与贝塞尔圆润度改造**、锁屏数字深度微调、单字修符与图片转字形、中英双语混排融合、字名改名、SHA-256 体检与实时预览），以及 3 张高清对比参考图（支持全屏弹窗查看）。
- **大文件分片原生导出**：导出 30MB+ 苹方 `.ttc` 时采用 1.5MB 分片流式写入 iOS 沙盒，杜绝 WebView 内存崩溃，导出完成自动弹出 iOS 原生分享面板（支持一键「存储到文件」/ AirDrop / 发送到 Filza、巨魔等）。
- **iPhone「文件」App 原生集成**：已开启 `UIFileSharingEnabled` 与 `LSSupportsOpeningDocumentsInPlace`，所有导出的字体文件都会自动留存在 **`文件 App → 我的 iPhone → Font Studio → Exports`**，并在 App 右上角「📂 已导出」中可随时再次分享或清理。
- **体积轻巧**：编译后的 `.ipa` 约 **2 ~ 4 MB**，极速自签。

---

## 方式一：无需 Mac，用 GitHub Actions 免费云端打包 `.ipa`（推荐）

由于苹果规定编译 `.ipa` 必须在 macOS + Xcode 环境下完成，本工程已内置 `.github/workflows/build-ipa.yml`，借助 GitHub 免费的 macOS 构建机约 2 分钟自动出包：

### 步骤 1：在 GitHub 新建仓库
1. 登录 [GitHub](https://github.com)，点击右上角 **「+」→ New repository**；
2. 仓库名填 `FontStudio-iOS`（公开 `Public` 或私有 `Private` 均可），点击 **Create repository**。

### 步骤 2：上传本文件夹内容到仓库
> 注意：请上传 **`FontStudio_iOS_IPA` 文件夹里面的所有文件**（确保仓库根目录直接有 `.github`、`FontStudioApp`、`project.yml`）。

**用 Git 命令行上传（在 `FontStudio_iOS_IPA` 目录中打开终端执行）：**
```bash
git init
git add .
git commit -m "init FontStudio iOS IPA project"
git branch -M main
git remote add origin https://github.com/你的用户名/FontStudio-iOS.git
git push -u origin main
```

### 步骤 3：下载编译好的 `.ipa`
1. 推送完成后，打开你的 GitHub 仓库页面，点击顶部 **Actions** 选项卡；
2. 点击正在运行或已变绿的 **Build FontStudio iOS IPA** 任务（也可以手动点右侧 **Run workflow** 触发）；
3. 等约 2 分钟构建完成后，拉到页面最底部的 **Artifacts** 区域；
4. 点击 **`FontStudio-v3.3.0-iOS-IPA`** 下载，解压即可获得 **`FontStudio-v3.3.0-iOS.ipa`**！

---

## 方式二：在 Mac 电脑本地用 Xcode 编译

如果你身边有 Mac（已安装 Xcode 15+）：
```bash
brew install xcodegen
cd FontStudio_iOS_IPA
xcodegen generate
open FontStudio.xcodeproj
```
在 Xcode 中选择你的 iPhone 真机并登录 Apple ID 签名，点击运行即可直接安装到手机；或执行 `xcodebuild` 打包为 `.ipa`。

---

## 苹果手机自签安装方式

拿到 `FontStudio-v3.3.0-iOS.ipa` 后，可任选以下方式安装到 iPhone：

1. **巨魔商店（TrollStore，永久免签推荐）**：直接将 `.ipa` 分享到 TrollStore 安装，永久有效不掉签。
2. **AltStore / SideStore（免费个人 Apple ID 自签）**：在手机上直接导入 `.ipa` 自签安装（7 天自动续签）。
3. **Sideloadly / 爱思助手（电脑端自签）**：电脑数据线连接 iPhone，拖入 `.ipa` 输入 Apple ID 一键自签安装。
4. **轻松签（ESign）/ 全能签 / 魔力签（证书自签）**：导入个人/企业/共享证书后签名安装。

---

## 手机端使用小贴士

- **导入字体**：点击各功能区的「选取字体」会直接呼出 iPhone 系统「文件」选择器，可从「我的 iPhone」或「iCloud 云盘」选择任意 `.ttf` / `.ttc`。
- **保存导出**：导出完成后会自动弹出 iOS 分享菜单，点击 **「存储到文件」** 即可保存到任意目录；同时文件也会自动备份在 `文件 → 我的 iPhone → Font Studio → Exports`。
