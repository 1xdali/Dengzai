#!/bin/zsh
set -eu
cd "${0:A:h}/.."

python3 - <<'PY'
import os, re, sys

errors = []

# 1. No duplicate hex color implementations outside Sources/Shared/HexColor.swift
hex_def_pat = re.compile(r'(?:convenience\s+)?init\s*\(\s*hex\s*:|srgbRed:.*>>\s*16')

# 2. Sources/Shared/ must not depend upward on App/Settings/Feature singletons
forbidden_shared_refs = re.compile(
    r'\b(AppDelegate|PreferencesController|ClockModel|NoteStore|NotchPreferences|ThemeStore|NotionFormStore|HydrationPreferences)\b'
)

# 3. SettingsSection must live only in Sources/Settings/SettingsControls.swift
settings_section_files = []

for dp, _, fns in os.walk('Sources'):
    for fn in fns:
        if not fn.endswith('.swift'):
            continue
        rel = os.path.join(dp, fn)
        txt = open(rel, encoding='utf-8', errors='ignore').read()
        code = '\n'.join(re.sub(r'//.*', '', line) for line in txt.splitlines())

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

print("PASS: architecture guardrails (HexColor, Shared layer boundary, SettingsSection)")
PY

# 4. Localization .strings syntax integrity
if [[ -d Resources/Localizations ]]; then
    for strings_file in Resources/Localizations/*.lproj/*.strings(N); do
        plutil -lint "$strings_file" >/dev/null
    done
    echo "PASS: localization .strings syntax lint"
fi
