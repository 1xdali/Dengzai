#!/bin/zsh
set -eu
cd "${0:A:h:h}"

if (( $# == 0 )); then
    print -u2 '用法：zsh tools/verify-preview.sh [logic|window|creation-theme|clock|card-toaster|companion-toolbar|companion-daylight|companion-music|onboarding|market-weather] ...'
    exit 2
fi

for scenario in "$@"; do
    case "$scenario" in
        logic|window|creation-theme|clock|card-toaster|companion-toolbar|companion-daylight|companion-music|onboarding|market-weather) ;;
        *) print -u2 -- "未知验收场景：$scenario"; exit 2 ;;
    esac
done

for scenario in "$@"; do
    print -- "验收：$scenario"
    case "$scenario" in
        logic) zsh test.sh ;;
        window) zsh test-window.sh ;;
        card-toaster)
            mkdir -p .build/clang
            swiftc -O -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/CardToasterPerformanceProbe.swift -o .build/card-toaster-performance-probe
            .build/card-toaster-performance-probe
            ;;
        companion-daylight)
            mkdir -p .build/clang
            swiftc -parse-as-library -D WINDOW_TRANSITION_TEST \
                -target arm64-apple-macos13.0 -module-cache-path .build/clang \
                Sources/**/*.swift tools/probes/CompanionDaylightProbe.swift -o .build/companion-daylight-probe
            .build/companion-daylight-probe
            ;;
        creation-theme) zsh test-window.sh --creation-theme ;;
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
        clock)
            mkdir -p .build/clang
            swiftc -O -whole-module-optimization -parse-as-library -D WINDOW_TRANSITION_TEST \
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
    esac
done
