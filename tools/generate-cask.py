#!/usr/bin/env python3
"""Generate a Homebrew Cask formula (dengzai.rb) for a Dengzai release."""
import sys
from pathlib import Path


def render_cask(version: str, sha256: str, repository: str) -> str:
    sha_line = "sha256 :no_check" if sha256 == ":no_check" else f'sha256 "{sha256}"'
    return f'''cask "dengzai" do
  version "{version}"
  {sha_line}

  url "https://github.com/{repository}/releases/download/v#{{version}}/Dengzai-#{{version}}-arm64.dmg"
  name "灯仔"
  name "Dengzai"
  name "Delight"
  desc "Lightweight macOS desktop clock, notch companion, short-note writer, and card toaster"
  homepage "https://github.com/{repository}"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on macos: ">= :ventura"
  depends_on arch: :arm64

  app "灯仔.app"

  uninstall quit: "local.dali.dengzai"

  postflight do
    system_command "/usr/bin/xattr",
                   args: ["-dr", "com.apple.quarantine", "#{{appdir}}/灯仔.app"],
                   must_succeed: false
  end

  zap trash: [
    "~/Library/Application Support/Dengzai",
    "~/Library/Preferences/local.dali.dengzai.plist",
    "~/Library/Preferences/local.dali.dengzai.Dengzai.plist",
    "~/Library/Preferences/local.dali.dengzai.Glint.plist",
    "~/Library/Preferences/local.dali.dengzai.Markets.plist",
    "~/Library/Preferences/local.dali.dengzai.Notch.plist",
    "~/Library/Preferences/local.dali.dengzai.WaterDropPlanet.plist",
  ]
end
'''


def main() -> None:
    if len(sys.argv) != 5:
        print(
            "Usage: generate-cask.py <version> <sha256> <owner/repo> <output-path>",
            file=sys.stderr,
        )
        sys.exit(2)
    version, sha256, repository, output = sys.argv[1:5]
    Path(output).write_text(render_cask(version, sha256, repository), encoding="utf-8")


if __name__ == "__main__":
    main()
