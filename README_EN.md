<div align="center">
  <img src="Resources/AppIcons/classic.png" width="112" height="112" alt="Delight App Icon" />
  <h1>Delight · 灯仔</h1>
  <p><strong>A restrained, tactile desktop companion for macOS</strong><br/>Notch Companion · Skeuomorphic Desktop Clock · Braun-inspired Card Toaster · Short Notes &amp; Notion Quick Form · AI Usage Tracking · Health Rhythm &amp; Edge Light</p>

  <p>
    <a href="README.md">简体中文</a> · <strong>English</strong>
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
  <img src="docs/assets/companion-bar.png" width="820" alt="Delight Notch Companion Bar" />
</div>

---

## Installation

> Requires **Apple Silicon (arm64)** and **macOS 13 Ventura or later**.

### Homebrew (Recommended)

Automatically clears the Gatekeeper quarantine attribute on install:

```sh
brew tap 1xdali/tap https://github.com/1xdali/Dengzai
brew trust 1xdali/tap
brew install --cask dengzai
```

Upgrade or uninstall:

```sh
brew upgrade --cask dengzai
brew uninstall --cask dengzai
```

### Direct DMG Download

Download the latest `Dengzai-<version>-arm64.dmg` from [GitHub Releases](https://github.com/1xdali/Dengzai/releases/latest) and drag `灯仔.app` into `/Applications`.

> Builds are currently ad-hoc signed (unnotarized). If macOS Gatekeeper warns on first launch, run once in Terminal:
>
> ```sh
> xattr -cr /Applications/灯仔.app
> ```

---

## Features

### Notch Companion
Fits MacBook notches and external displays with **Classic, Braun Charcoal & Obsidian Glass** styles, **fullscreen auto-hide**, Standard/Compact presets, drag-and-drop toolbar slots, Apple Music / Spotify / Podcasts / MyGo Music controls, live Binance perpetual tickers, and **AI subscription usage tracking**.

### Desktop Clock
**9 tactile themes** (Metal, Terminal, Delight, Silicone, Pixel, Blueprint, Pure White, Pure Black, Trading) with a physical lever to shuffle themes, city weather mini-display, multi-ticker & **AI usage** marquee rotation, and hardware mute switch.

<table>
  <tr>
    <td align="center" width="33%"><img src="docs/assets/skins/clock-metal.webp" width="240" alt="Metal" /><br /><sub><b>Metal</b></sub></td>
    <td align="center" width="33%"><img src="docs/assets/skins/clock-terminal.webp" width="240" alt="Terminal" /><br /><sub><b>Terminal</b></sub></td>
    <td align="center" width="33%"><img src="docs/assets/skins/clock-lamp.webp" width="240" alt="Delight" /><br /><sub><b>Delight</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/clock-silicone.webp" width="240" alt="Silicone" /><br /><sub><b>Silicone</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-pixel.webp" width="240" alt="Pixel" /><br /><sub><b>Pixel</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-blueprint.webp" width="240" alt="Blueprint" /><br /><sub><b>Blueprint</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/clock-white.webp" width="240" alt="Pure White" /><br /><sub><b>Pure White</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-black.webp" width="240" alt="Pure Black" /><br /><sub><b>Pure Black</b></sub></td>
    <td align="center"><img src="docs/assets/skins/clock-trading.webp" width="240" alt="Trading" /><br /><sub><b>Trading</b></sub></td>
  </tr>
</table>

### Card Toaster
Braun-inspired card toaster with a tactile spring lever and **6 collectible card styles** (Specimen, Receipt, Telemetry, 35mm Film, Boarding Pass, and **Kindle E-Ink**), WYSIWYG composer & editor, **X / Twitter tweet card maker** (supporting long tweets, images & quoted tweets), searchable archive overview, semantic multi-page HD PNG export (`Auto` / `3:4` / `9:16` / `1:1`) with custom watermark & serial toggles, and **one-click AirDrop / system share**.

<table>
  <tr>
    <td align="center" width="20%"><img src="docs/assets/skins/card-specimen.webp" width="160" alt="Specimen" /><br /><sub><b>Specimen</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-receipt.webp" width="160" alt="Receipt" /><br /><sub><b>Receipt</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-telemetry.webp" width="160" alt="Telemetry" /><br /><sub><b>Telemetry</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-film.webp" width="160" alt="35mm Film" /><br /><sub><b>35mm Film</b></sub></td>
    <td align="center" width="20%"><img src="docs/assets/skins/card-boardingPass.webp" width="160" alt="Boarding Pass" /><br /><sub><b>Boarding Pass</b></sub></td>
  </tr>
</table>

### Creation & Notion Form
Distraction-free Zen writer with Markdown, image paste, **12 custom skins**, and multi-destination saving (**Notion, Apple Notes, flomo, Obsidian**), plus a floating Notion database quick-entry form (`⌘↵` to submit).

<table>
  <tr>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-lamp.webp" width="190" alt="Delight" /><br /><sub><b>Delight</b></sub></td>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-pixel.webp" width="190" alt="Pixel" /><br /><sub><b>Pixel</b></sub></td>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-blueprint.webp" width="190" alt="Blueprint" /><br /><sub><b>Blueprint</b></sub></td>
    <td align="center" width="25%"><img src="docs/assets/skins/creation-silicone.webp" width="190" alt="Silicone" /><br /><sub><b>Silicone</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/creation-terminal.webp" width="190" alt="Terminal" /><br /><sub><b>Terminal</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-white.webp" width="190" alt="Pure White" /><br /><sub><b>Pure White</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-black.webp" width="190" alt="Pure Black" /><br /><sub><b>Pure Black</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-shinchan.webp" width="190" alt="Shinchan" /><br /><sub><b>Shinchan</b></sub></td>
  </tr>
  <tr>
    <td align="center"><img src="docs/assets/skins/creation-tiga.webp" width="190" alt="Tiga" /><br /><sub><b>Tiga</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-iron-man.webp" width="190" alt="Iron Man" /><br /><sub><b>Iron Man</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-wukong.webp" width="190" alt="Wukong" /><br /><sub><b>Wukong</b></sub></td>
    <td align="center"><img src="docs/assets/skins/creation-batman.webp" width="190" alt="Batman" /><br /><sub><b>Batman</b></sub></td>
  </tr>
</table>

### AI Subscription Usage Tracking
Track remaining quota and reset windows for **Codex, Claude, Antigravity, and Grok** from **Settings → AI Usage**, surfaced natively in Notch Companion toolbar slots and the Desktop Clock top marquee.

### Health & Screen Edge Light
Configures **Hydration, Look Far, Stand Up, and Deep Breath** through a **natural-language Health Rhythm Pact**—tap inline pills in a single readable sentence to set active hours, lunch quiet window, and each track's cadence. Triggers GPU-composited borderless screen-edge halo glow (100% click-through, automatic fullscreen skip) paired with unified capsule toast banners, 60fps vector micro-animations, 6 curated optical color presets, and one-click reset.

---

## Privacy & Local-First

- **Zero telemetry, no accounts**: All local data lives under `~/Library/Application Support/Dengzai/` and can be revealed or trashed in one click from Settings.
- **Local encrypted credential vault**: Notion tokens and flomo webhooks are encrypted on disk using `CryptoKit` **AES-256-GCM + HKDF-SHA256** bound to your Mac's hardware UUID (`0700` dir / `0600` atomic writes) — avoiding repeated Keychain password prompts across ad-hoc Homebrew upgrades.
- **Explicit network controls**: Market (Binance) and weather (Open-Meteo) networking can be toggled independently in **Settings → Network & Privacy**; note saving and X tweet card fetching (`api.fxtwitter.com` / `twimg.com`) only connect on explicit user action.

---

## Build from Source

Requires macOS 13+ and Xcode Command Line Tools (pure Swift / AppKit / SwiftUI):

```sh
git clone https://github.com/1xdali/Dengzai.git
cd Dengzai

zsh tools/restart-preview.sh   # Build & restart dist/灯仔.app
zsh test.sh                    # Run architecture guardrails & unit tests
zsh tools/package.sh           # Build local DMG (dist/灯仔.dmg)
```

- Documentation (Chinese): [Usage](docs/usage.md)
- Branch note: Keep the `system` branch intact (historical multi-plugin milestone).

---

## Credits

Built with inspiration and open-source assets from (full notices bundled in **Settings → About → Open Source Licenses**):

- [Glint](https://github.com/salahu01/glint-app) · [Bloub](https://github.com/jeremy-prt/bloub) · [Phosphor Icons](https://phosphoricons.com)
- [Ark Pixel Font](https://github.com/TakWolf/ark-pixel-font) · [ZCOOL KuaiLe](https://github.com/googlefonts/zcool-kuaile)
- [Natural Earth](https://www.naturalearthdata.com)

## License

Released under the [MIT License](LICENSE).
