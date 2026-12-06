cask "dengzai" do
  version "1.14.0"
  sha256 "d33a0b5765a3012ceffada8858abee4029e03985920702a80aefc0b48a148399"

  url "https://github.com/1xdali/Dengzai/releases/download/v#{version}/Dengzai-#{version}-arm64.dmg"
  name "灯仔"
  name "Dengzai"
  name "Delight"
  desc "Desktop clock, notch companion, short-note writer, and card toaster"
  homepage "https://github.com/1xdali/Dengzai"

  livecheck do
    url :url
    strategy :github_latest
  end

  depends_on arch: :arm64
  depends_on macos: :ventura

  app "灯仔.app"

  postflight_steps do
    run "/usr/bin/xattr",
        args:         ["-dr", "com.apple.quarantine", "{{appdir}}/灯仔.app"],
        must_succeed: false
  end

  uninstall quit: "local.dali.dengzai"

  zap trash: [
    "~/Library/Application Support/Dengzai",
    "~/Library/Preferences/local.dali.dengzai.Dengzai.plist",
    "~/Library/Preferences/local.dali.dengzai.Glint.plist",
    "~/Library/Preferences/local.dali.dengzai.Markets.plist",
    "~/Library/Preferences/local.dali.dengzai.Notch.plist",
    "~/Library/Preferences/local.dali.dengzai.plist",
    "~/Library/Preferences/local.dali.dengzai.WaterDropPlanet.plist",
  ]
end
