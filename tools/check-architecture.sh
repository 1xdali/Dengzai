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

# 4. No legacy login Keychain APIs (all credentials must go through CredentialVault)
keychain_pat = re.compile(r'\b(SecItemAdd|SecItemCopyMatching|SecItemUpdate|SecItemDelete)\b|^\s*import\s+Security\b', re.M)

# 5. No hardcoded Application Support/Dengzai paths outside Sources/Shared/DengzaiData.swift
hardcoded_data_dir_pat = re.compile(r'Application Support/Dengzai')

# 6. No direct URLSession networking inside Sources/Clock/
urlsession_pat = re.compile(r'\bURLSession\b')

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

        if keychain_pat.search(code):
            errors.append(f"Legacy Keychain API in {rel} — use Sources/Shared/CredentialVault.swift")

        if rel != 'Sources/Shared/DengzaiData.swift' and hardcoded_data_dir_pat.search(code):
            errors.append(f"Hardcoded data directory in {rel} — use Sources/Shared/DengzaiData.swift")

        if rel.startswith('Sources/Clock/') and urlsession_pat.search(code):
            errors.append(f"Direct URLSession call in {rel} — keep networking in Sources/Integrations/")

if settings_section_files != ['Sources/Settings/SettingsControls.swift']:
    errors.append(f"SettingsSection must be defined only in Sources/Settings/SettingsControls.swift, found: {settings_section_files}")

# 7. Release version parity between tools/release-defaults.env and Casks/dengzai.rb
env_txt = open('tools/release-defaults.env', encoding='utf-8').read()
cask_txt = open('Casks/dengzai.rb', encoding='utf-8').read()
env_ver = re.search(r'^DEFAULT_DENGZAI_VERSION=(.+)$', env_txt, re.M)
cask_ver = re.search(r'^\s*version\s+"([^"]+)"', cask_txt, re.M)
if not env_ver or not cask_ver or env_ver.group(1).strip() != cask_ver.group(1).strip():
    errors.append(f"Version mismatch: release-defaults.env={env_ver.group(1).strip() if env_ver else None} vs Casks/dengzai.rb={cask_ver.group(1).strip() if cask_ver else None}")

# 8. No broken relative Markdown/image links in root READMEs & docs/usage.md
link_pat = re.compile(r'(?:\]\(|src=")([^)"#]+)')
for md in ['README.md', 'README_EN.md', 'docs/usage.md']:
    if not os.path.isfile(md):
        continue
    base = os.path.dirname(md) or '.'
    for target in link_pat.findall(open(md, encoding='utf-8').read()):
        if target.startswith(('http://', 'https://', 'mailto:', '#')):
            continue
        resolved = os.path.normpath(os.path.join(base, target))
        if not os.path.exists(resolved):
            errors.append(f"Broken link in {md}: {target} (resolved: {resolved})")

if errors:
    for err in errors:
        print(f"ARCH FAIL: {err}", file=sys.stderr)
    sys.exit(1)

print("PASS: architecture guardrails (HexColor, Shared boundary, SettingsSection, CredentialVault, DengzaiData, Clock networking, Cask version parity, Markdown links)")
PY

# 8. No tracked build artifacts (.build/ or dist/)
tracked_artifacts=$(git ls-files .build dist)
if [[ -n "$tracked_artifacts" ]]; then
    print -u2 "ARCH FAIL: tracked build artifacts found:\n$tracked_artifacts"
    exit 1
fi
echo "PASS: no tracked .build/ or dist/ artifacts"

# 9. Homebrew Cask Ruby syntax check
ruby -c Casks/dengzai.rb >/dev/null
echo "PASS: Casks/dengzai.rb syntax lint"

# 10. Localization .strings syntax integrity & en / zh-Hant key parity
if [[ -d Resources/Localizations ]]; then
    for strings_file in Resources/Localizations/*.lproj/*.strings(N); do
        plutil -lint "$strings_file" >/dev/null
    done
    python3 - <<'PY'
import json, subprocess, sys

def load_strings(path):
    return json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', path]))

en = load_strings('Resources/Localizations/en.lproj/Localizable.strings')
zh_hant = load_strings('Resources/Localizations/zh-Hant.lproj/Localizable.strings')
only_en = sorted(set(en) - set(zh_hant))
only_hant = sorted(set(zh_hant) - set(en))
if only_en or only_hant:
    print(f"ARCH FAIL: localization key mismatch (only in en: {len(only_en)}, only in zh-Hant: {len(only_hant)})", file=sys.stderr)
    sys.exit(1)
PY
    echo "PASS: localization .strings syntax & en/zh-Hant key parity"
fi
