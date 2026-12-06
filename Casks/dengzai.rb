cask "dengzai" do
  version "1.14.0"
  sha256 :no_check

  url "https://github.com/1xdali/Dengzai/releases/download/v#{version}/Dengzai-#{version}-arm64.dmg"
  name "灯仔"
  name "Dengzai"
  name "Delight"
  desc "Lightweight macOS desktop clock, notch companion, short-note writer, and card toaster"
  homepage "https://github.com/1xdali/Dengzai"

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
                   args: ["-dr", "com.apple.quarantine", "#{appdir}/灯仔.app"],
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
