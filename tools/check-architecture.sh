#!/bin/zsh
set -eu
cd "${0:A:h}/.."

python3 - <<'PY'
import json, os, re, sys

errors = []

# 1. Manifest parity: Plugins/Features/*/plugin.json <-> Sources/Shared/FeaturePluginID.swift
manifest_ids = set()
for entry in sorted(os.listdir('Plugins/Features')):
    if entry.startswith('_'):
        continue
    manifest = os.path.join('Plugins/Features', entry, 'plugin.json')
    if os.path.isfile(manifest):
        data = json.load(open(manifest, encoding='utf-8'))
        manifest_ids.add(data['id'])

feature_id_src = open('Sources/Shared/FeaturePluginID.swift', encoding='utf-8').read()
enum_ids = set(re.findall(r'case\s+\w+\s*=\s*"([a-z0-9-]+)"', feature_id_src))
if manifest_ids != enum_ids:
    errors.append(f"FeaturePluginID mismatch vs Plugins/Features/*/plugin.json: enum={sorted(enum_ids)} manifests={sorted(manifest_ids)}")

# 2. No stray raw built-in plugin ID literals outside Sources/Shared/FeaturePluginID.swift
plugin_id_pat = re.compile(r'"(' + '|'.join(re.escape(i) for i in sorted(manifest_ids)) + r')"')
allowed_raw_plugin_id_files = {
    'Sources/Shared/FeaturePluginID.swift',
    # URLQueryItem(name: "exchange", value: "BINANCE") is a TradingView query parameter, not a plugin ID.
    'Sources/Integrations/Market/TradingViewMarketArtwork.swift',
}

# 3. No duplicate hex color implementations outside Sources/Shared/HexColor.swift
hex_def_pat = re.compile(r'(?:convenience\s+)?init\s*\(\s*hex\s*:|srgbRed:.*>>\s*16')

# 4. Sources/Shared/ must not depend upward on App/Settings/Feature singletons
forbidden_shared_refs = re.compile(
    r'\b(AppDelegate|PreferencesController|PluginManager|ClockModel|NoteStore|FlightStore|'
    r'PlanetStore|CalcPadStore|AmbientLightStore|HissoryTracker|AnswerBookWindow|'
    r'NotchPreferences|ThemeStore)\b'
)

# 5. SettingsSection must live only in Sources/Settings/SettingsControls.swift
settings_section_files = []

for dp, _, fns in os.walk('Sources'):
    for fn in fns:
        if not fn.endswith('.swift'):
            continue
        rel = os.path.join(dp, fn)
        txt = open(rel, encoding='utf-8', errors='ignore').read()
        # Strip single-line comments for cleaner checks
        code = '\n'.join(re.sub(r'//.*', '', line) for line in txt.splitlines())

        if rel not in allowed_raw_plugin_id_files:
            matches = plugin_id_pat.findall(code)
            if matches:
                errors.append(f"Raw plugin ID literal(s) {sorted(set(matches))} in {rel} — use FeaturePluginID instead")

        if rel != 'Sources/Shared/HexColor.swift' and hex_def_pat.search(code):
            errors.append(f"Duplicate hex color implementation in {rel} — use Sources/Shared/HexColor.swift")

        if rel.startswith('Sources/Shared/'):
            upward = forbidden_shared_refs.findall(code)
            if upward:
                errors.append(f"Layer inversion in {rel}: references {sorted(set(upward))}")

        if re.search(r'\bstruct\s+SettingsSection\b', code):
            settings_section_files.append(rel)

if settings_section_files != ['Sources/Settings/SettingsControls.swift']:
    errors.append(f"SettingsSection must be defined only in Sources/Settings/SettingsControls.swift, found: {settings_section_files}")

if errors:
    for err in errors:
        print(f"ARCH FAIL: {err}", file=sys.stderr)
    sys.exit(1)

print("PASS: architecture guardrails (FeaturePluginID, HexColor, Shared layer boundary, SettingsSection)")
PY

# 6. Localization .strings syntax integrity
if [[ -d Resources/Localizations ]]; then
    for strings_file in Resources/Localizations/*.lproj/*.strings(N); do
        plutil -lint "$strings_file" >/dev/null
    done
    echo "PASS: localization .strings syntax lint"
fi
