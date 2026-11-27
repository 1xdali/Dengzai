#!/bin/zsh
set -eu
cd "${0:A:h:h}"

if (( $# == 0 )); then
    print -u2 '用法：zsh tools/verify-preview.sh [logic|window|creation-theme|clock|companion-toolbar|companion-daylight|companion-music|flight|hissory-icon|hissory-theme|onboarding|plugins|plugin-launcher|answer-book|calc-pad|water-drop|market-weather] ...'
    exit 2
fi

for scenario in "$@"; do
    case "$scenario" in
        logic|window|creation-theme|clock|companion-toolbar|companion-daylight|companion-music|flight|hissory-icon|hissory-theme|onboarding|plugins|plugin-launcher|answer-book|calc-pad|water-drop|market-weather) ;;
        *) print -u2 -- "未知验收场景：$scenario"; exit 2 ;;
    esac
done

for scenario in "$@"; do
    print -- "验收：$scenario"
    case "$scenario" in
        logic) zsh test.sh ;;
        window) zsh test-window.sh ;;
        companion-daylight)
            mkdir -p .build/clang
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/CompanionDaylightProbe.swift -o .build/companion-daylight-probe
            .build/companion-daylight-probe
            ;;
        creation-theme) zsh test-window.sh --creation-theme ;;
        plugin-launcher)
            mkdir -p .build/clang
            swiftc -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/PluginLauncherProbe.swift -o .build/plugin-launcher-probe
            .build/plugin-launcher-probe
            ;;
        companion-music)
            mkdir -p .build/clang
            swiftc -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/SpotifyCompanionProbe.swift \
                -o .build/companion-music-probe
            .build/companion-music-probe
            ;;
        companion-toolbar)
            mkdir -p .build/clang
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/CompanionToolbarPreviewProbe.swift \
                -o .build/companion-toolbar-preview-probe
            if [[ "${DENGZAI_VERIFY_POINTER:-0}" == 1 ]]; then
                .build/companion-toolbar-preview-probe --drag
            else
                .build/companion-toolbar-preview-probe
            fi
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/CompanionTrayDividerProbe.swift \
                -o .build/companion-tray-divider-probe
            .build/companion-tray-divider-probe
            ;;
        market-weather)
            mkdir -p .build/clang .build/custom-market-weather
            swiftc -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/MarketWeatherSettingsProbe.swift \
                -o .build/custom-market-weather/ui-probe
            .build/custom-market-weather/ui-probe
            ;;
        answer-book)
            mkdir -p .build/clang
            swiftc -parse-as-library -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/AnswerBook/*.swift Sources/Shared/DengzaiData.swift Sources/Plugins/AnswerBookProtocol.swift Plugins/Features/answer-book/Library.swift Sources/Windows/ControlFloatingPanel.swift tools/probes/AnswerBookProbe.swift -o .build/answer-book-probe
            .build/answer-book-probe
            ;;
        calc-pad)
            mkdir -p .build/clang
            swiftc -O -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/CalcPadProbe.swift \
                -o .build/calc-pad-probe
            .build/calc-pad-probe
            ;;
        water-drop)
            zsh tools/build-plugins.sh
            mkdir -p .build/clang
            swiftc -O -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/WaterDropPlanetProbe.swift \
                -o .build/water-drop-probe
            DENGZAI_WATER_DROP_ROOT="${TMPDIR:-/tmp}/water-drop-probe-$$" \
                DENGZAI_WATER_DROP_DEFAULTS="water-drop-probe-$$" .build/water-drop-probe
            ;;
        clock)
            mkdir -p .build/clang
            swiftc -O -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/ClockThemeSwitchProbe.swift \
                -o .build/clock-theme-switch-probe
            .build/clock-theme-switch-probe
            .build/clock-theme-switch-probe --without-market
            .build/clock-theme-switch-probe --pixel-start --settings
            ;;
        onboarding)
            mkdir -p .build/clang
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/OnboardingPreviewProbe.swift \
                -o .build/onboarding-preview-probe
            probe_app="$PWD/.build/OnboardingPreview.app"
            mkdir -p "$probe_app/Contents/MacOS" "$probe_app/Contents/Resources"
            cp .build/onboarding-preview-probe "$probe_app/Contents/MacOS/OnboardingPreview"
            cp Resources/AppIcon.icns "$probe_app/Contents/Resources/"
            ditto Resources/Fonts "$probe_app/Contents/Resources/Fonts"
            cat > "$probe_app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>OnboardingPreview</string>
<key>CFBundleIdentifier</key><string>local.dali.dengzai.onboarding-preview</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
            "$probe_app/Contents/MacOS/OnboardingPreview"
            ;;
        plugins)
            mkdir -p .build/clang
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/PluginSettingsProbe.swift -o .build/plugin-settings-probe
            .build/plugin-settings-probe
            ;;
        flight)
            if [[ ! -x .build/plugins/flight || ! -x .build/plugins/hissory ]]; then
                print -u2 '缺少插件程序，请先运行 zsh tools/restart-preview.sh。'
                exit 1
            fi
            python3 tools/check-feature-plugins.py
            ;;
        hissory-icon)
            probe_app="$PWD/.build/HissoryIconProbe.app"
            mkdir -p .build/clang "$probe_app/Contents/MacOS" "$probe_app/Contents/Resources"
            swiftc -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/HissoryForegroundIconProbe.swift \
                -o "$probe_app/Contents/MacOS/HissoryIconProbe"
            ditto Resources/AppIcons "$probe_app/Contents/Resources/AppIcons"
            cat > "$probe_app/Contents/Info.plist" <<'PLIST'
<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0"><dict>
<key>CFBundleExecutable</key><string>HissoryIconProbe</string>
<key>CFBundleIdentifier</key><string>local.dali.dengzai.hissory-icon-probe</string>
<key>CFBundlePackageType</key><string>APPL</string>
</dict></plist>
PLIST
            "$probe_app/Contents/MacOS/HissoryIconProbe"
            ;;
        hissory-theme)
            mkdir -p .build/clang
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/HissoryRecordThemeProbe.swift \
                -o .build/hissory-record-theme-probe
            .build/hissory-record-theme-probe
            ;;
    esac
done
