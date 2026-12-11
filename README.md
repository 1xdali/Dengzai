<div align="center">
  <img src="Resources/AppIcons/classic.png" width="112" height="112" alt="灯仔 App Icon" />
  <h1>灯仔 · Delight</h1>
  <p><strong>macOS 上克制而专注的桌面伴侣</strong><br/>顶部陪伴栏 · 拟物桌面时钟 · 博朗风吐卡机 · 短笔记与 Notion 表格速记 · AI 用量追踪 · 健康节律与屏幕光环</p>

  <p>
    <strong>简体中文</strong> · <a href="README_EN.md">English</a>
  </p>

  <p>
    <a href="https://github.com/1xdali/Dengzai/releases/latest">
      <img src="https://img.shields.io/github/v/release/1xdali/Dengzai?style=flat-square&color=F04A1A&label=Release" alt="Latest Release" />
    </a>
    <img src="https://img.shields.io/badge/macOS-13.0%2B-111112?style=flat-square&logo=apple&logoColor=white" alt="macOS 13+" />
    <img src="https://img.shields.io/badge/Apple_Silicon-arm64-111112?style=flat-square" alt="Apple Silicon" />
    <img src="https://img.shields.io/badge/Swift-Native-F05138?style=flat-square&logo=swift&logoColor=white" alt="Swift Native" />
    <a href="Casks/dengzai.rb">
      <img src="https://img.shields.io/badge/Homebrew-Cask-FBB040?style=flat-square&logo=homebrew&logoColor=black" alt="Homebrew Cask" />
    </a>
    <a href="LICENSE">
      <img src="https://img.shields.io/badge/License-MIT-22C55E?style=flat-square" alt="MIT License" />
    </a>
  </p>

  <br/>
  <img src="docs/assets/companion-bar.png" width="820" alt="灯仔顶部陪伴栏" />
</div>

---

## 安装

> 支持 **Apple Silicon（M 系列芯片）** · **macOS 13 Ventura 及以上**。

### Homebrew（推荐）

无需手动绕过 Gatekeeper，安装脚本会自动清理隔离属性：

```sh
brew tap 1xdali/tap https://github.com/1xdali/Dengzai
brew trust 1xdali/tap
brew install --cask dengzai
```

后续升级与卸载：

```sh
brew upgrade --cask dengzai
brew uninstall --cask dengzai
```

### 手动下载 DMG

前往 [Releases](https://github.com/1xdali/Dengzai/releases/latest) 下载最新的 `Dengzai-<版本>-arm64.dmg`，拖入「应用程序」文件夹。

> 本项目目前采用免费临时签名（未经过 Apple 公证）。若首次打开提示「已损坏」或「无法验证开发者」，在终端执行一次即可：
>
> ```sh
> xattr -cr /Applications/灯仔.app
> ```

---

## 核心功能

### 顶部陪伴栏（Companion）
贴合刘海与外接屏，支持「经典 / 博朗炭黑 / 黑曜玻璃」三套外观、**全屏自动隐藏**、标准 / 简洁预设与自定义槽位拖拽；集成 Apple Music / Spotify / 播客 / MyGo Music 控制、币安永续合约实时行情与 **AI 订阅用量追踪**。

### 拟物桌面时钟（Clock）
内置 **9 套拟物主题**（金属、终端、灯仔、软胶、像素、蓝图、纯白、纯黑、交易），拉动左侧物理摇杆即可随机换肤；自带城市天气小屏、多合约与 **AI 用量** 顶栏轮播及机身声音拨片。

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/assets/skins/clock-metal.webp" width="240" alt="金属" /><br /><sub><b>金属</b></sub></td>
    <td align="center" width="33%"><img src="docs/assets/skins/clock-terminal.webp" width="240" alt="终端" /><br /><sub><b>终端</b></sub></td>
    <td align="center" width="33%"><img src="docs/assets/skins/clock-lamp.webp" width="240" alt="灯仔" /><br /><sub><b>灯仔</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/clock-silicone.webp" width="240" alt="软胶" /><br /><sub><b>软胶</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-pixel.webp" width="240" alt="像素" /><br /><sub><b>像素</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-blueprint.webp" width="240" alt="蓝图" /><br /><sub><b>蓝图</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/clock-white.webp" width="240" alt="纯白" /><br /><sub><b>纯白</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-black.webp" width="240" alt="纯黑" /><br /><sub><b>纯黑</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-trading.webp" width="240" alt="交易" /><br /><sub><b>交易</b></sub></td>
  </tr>
</table>

### 吐卡机（Card Toaster）
博朗工业风抽卡机，下拉金属拉杆随机弹出藏品小卡。内置 **6 种主题**（标本、小票、终端、胶片、票根、**Kindle 墨水屏**），支持所见即所得写卡与编辑、**X / Twitter 推文一键制卡**（支持长推文、配图与引用推文）、卡包总览检索、**长图 / 3:4 小红书 / 9:16 / 1:1** 语义分页高清导出与自定义水印，以及**一键 AirDrop / 系统分享到手机**。

<table>
  <tr>
    <td align="center" width="20%"><img src="docs/assets/skins/card-specimen.webp" width="160" alt="标本" /><br /><sub><b>标本</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-receipt.webp" width="160" alt="小票" /><br /><sub><b>小票</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-telemetry.webp" width="160" alt="终端" /><br /><sub><b>终端</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-film.webp" width="160" alt="胶片" /><br /><sub><b>胶片</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-boardingPass.webp" width="160" alt="票根" /><br /><sub><b>票根</b></sub></td>
  </tr>
</table>

### 创作与表格速记（Creation）
禅模式短笔记，支持 Markdown、图片粘贴与 **12 套主题皮肤**，可保存至 **Notion、Apple 备忘录、flomo、Obsidian**；独立浮窗「Notion 表格速记」支持自定义字段顺序与 `⌘↵` 快速写入。

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-lamp.webp" width="190" alt="灯仔" /><br /><sub><b>灯仔</b></sub></td>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-pixel.webp" width="190" alt="像素" /><br /><sub><b>像素</b></sub></td>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-blueprint.webp" width="190" alt="蓝图" /><br /><sub><b>蓝图</b></sub></td>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-silicone.webp" width="190" alt="软胶" /><br /><sub><b>软胶</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/creation-terminal.webp" width="190" alt="终端" /><br /><sub><b>终端</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-white.webp" width="190" alt="纯白" /><br /><sub><b>纯白</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-black.webp" width="190" alt="纯黑" /><br /><sub><b>纯黑</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-shinchan.webp" width="190" alt="小新" /><br /><sub><b>小新</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/creation-tiga.webp" width="190" alt="迪迦" /><br /><sub><b>迪迦</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-iron-man.webp" width="190" alt="钢铁侠" /><br /><sub><b>钢铁侠</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-wukong.webp" width="190" alt="悟空" /><br /><sub><b>悟空</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-batman.webp" width="190" alt="蝙蝠侠" /><br /><sub><b>蝙蝠侠</b></sub></td>
  </tr>
</table>

### AI 订阅用量追踪（AI Usage）
原生追踪 **Codex、Claude、Antigravity、Grok** 订阅额度与周期重置进度，在「设置 → AI 用量」中统一配置，并可直接接入顶部陪伴栏自定义槽位与桌面时钟顶栏轮播。

### 健康与屏幕光环（Health & Edge Light）
以**自然语言健康节律契约**把**喝水、看远处、站起来、深呼吸**融进同一段可读、可点选的日常约定：在设置中像读一句话一样直接调整生效时段、午休免打扰与四轨提醒间隔。触发时以纯 GPU 硬件合成的全屏边缘柔光（无硬边、100% 鼠标穿透、全屏观影自动跳过）配合统一胶囊轻提示与专属 60fps 矢量微动效温柔提醒，支持 6 色光学预设自定义与一键恢复默认。

更多交互细节、快捷键与配置方式见 [使用说明](docs/usage.md)。

---

## 隐私与本地优先

- **100% 本地优先，零遥测**：不收集使用数据，不要求注册账号，所有本机数据统一存放在 `~/Library/Application Support/Dengzai/`，可在设置中一键打开或清空。
- **本机加密凭证库**：Notion 集成密钥与 flomo Webhook 采用 `CryptoKit` **AES-256-GCM + HKDF-SHA256** 绑定本机硬件 UUID 加密保存（目录 `0700` / 文件 `0600` 原子写入），无需依赖系统登录钥匙串，Homebrew 升级零弹窗。
- **联网完全可控**：行情（Binance）与天气（Open-Meteo）联网均可在「设置 → 网络与隐私」独立关闭；笔记写入与 X 推文制卡（`api.fxtwitter.com` / `twimg.com`）仅在主动操作时直连目标接口；AI 用量追踪仅在启用对应服务后按需查询。

---

## 从源码构建

需要 macOS 13+ 与 Xcode Command Line Tools（纯 Swift / AppKit / SwiftUI，无第三方重型依赖）：

```sh
git clone https://github.com/1xdali/Dengzai.git
cd Dengzai

zsh tools/restart-preview.sh   # 构建并重启 dist/灯仔.app
zsh test.sh                    # 运行架构护栏与全部单元测试
zsh tools/package.sh           # 生成本地签名 DMG（dist/灯仔.dmg）
```

### 目录结构

```text
Sources/
  App/          应用入口、菜单栏、新手引导与全局协调
  Clock/        拟物桌面时钟、9 套主题、摇杆与天气小屏
  Companion/    顶部陪伴栏、全屏隐藏监测、媒体与行情条
  CardToaster/  吐卡机、6 种藏品卡（含 Kindle 墨水屏）、X 推文制卡、AirDrop 分享与分页导出
  Creation/     短笔记编辑器、纸纹主题与多目标保存
  NotionForm/   Notion 表格速记浮窗
  Health/       四轨健康节律（含自然语言契约、喝水调度、边缘柔光与统一胶囊轻提示）
  Integrations/ AI 用量追踪（Codex/Claude/Antigravity/Grok）、媒体控制、行情与天气集成
  Settings/     独立设置窗口与开源许可
  Shared/       DengzaiData、CredentialVault、多语言与基础工具
Resources/      图标、字体、多语言目录与随包素材
Tests/          逻辑、状态机、持久化与窗口回归测试
Casks/          Homebrew Cask 定义（dengzai.rb）
docs/           使用说明与展示素材
```

- 使用文档：[使用说明](docs/usage.md)
- 分支说明：`system` 分支保留此前完整多插件体系的阶段性里程碑，请勿删除。

---

## 致谢

感谢以下优秀的开源项目与字体素材（完整许可文本内置于「设置 → 关于灯仔 → 开源许可」）：

- [Glint](https://github.com/salahu01/glint-app) · [Bloub](https://github.com/jeremy-prt/bloub) · [Phosphor Icons](https://phosphoricons.com)
- [Ark Pixel Font 方舟像素字体](https://github.com/TakWolf/ark-pixel-font) · [ZCOOL KuaiLe 站酷快乐体](https://github.com/googlefonts/zcool-kuaile)
- [Natural Earth](https://www.naturalearthdata.com)

## 开源协议

本项目基于 [MIT License](LICENSE) 开源。
