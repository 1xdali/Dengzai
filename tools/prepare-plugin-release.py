#!/usr/bin/env python3
"""Prepare a complete catalog and copy only packages with an increased version."""
import hashlib
import json
import re
import shutil
import sys
from pathlib import Path
from urllib.parse import urlsplit


def version(value):
    if not re.fullmatch(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)', value):
        sys.exit(f'Invalid plugin version: {value}')
    return tuple(map(int, value.split('.')))


base, sequence, minimum_build, previous, output = sys.argv[1:]
url = urlsplit(base)
if not (url.scheme == 'https' and url.netloc and not url.username and not url.password
        and not url.query and not url.fragment and re.search(r'/download/plugins-[0-9]+(?:-[0-9]+-[0-9]+)?$', url.path)):
    sys.exit('Invalid public plugin release URL')
maximum = 2**63 - 1
sequence, minimum_build = int(sequence), int(minimum_build)
prior = json.loads(Path(previous).read_bytes()) if previous else {'sequence': 0, 'entries': []}
if not (prior['sequence'] < sequence <= maximum and 0 < minimum_build <= maximum):
    sys.exit('Catalog sequence must increase and host build must be positive')
old = {entry['listing']['id']: entry for entry in prior['entries']}
result = []
out = Path(output)
assets = out / 'packages'
assets.mkdir(parents=True, exist_ok=False)
for entry in json.loads(Path('.build/plugins/PluginCatalog.json').read_bytes()):
    identifier = entry['id']
    revision = version(entry['version'])
    previous_entry = old.pop(identifier, None)
    if previous_entry:
        prior_version = version(previous_entry['listing']['version'])
        if revision < prior_version:
            sys.exit(f'{identifier}: version decreased')
        if revision == prior_version:
            result.append(previous_entry)
            continue
    source = Path('dist/plugins') / f"{identifier}-{entry['version']}.dzplugin"
    if source.stat().st_size > 20 * 1024 * 1024 or hashlib.sha256(source.read_bytes()).hexdigest() != entry['sha256']:
        sys.exit(f'{identifier}: plugin package too large or checksum mismatch')
    manifest = json.loads(Path(f'Plugins/Features/{identifier}/plugin.json').read_bytes())
    required_build = manifest.get('minimumHostBuild', minimum_build)
    if type(required_build) is not int or not 0 < required_build <= maximum:
        sys.exit(f'{identifier}: invalid minimumHostBuild')
    filename = f"{identifier}-{entry['version']}-{entry['sha256']}.dzplugin"
    shutil.copyfile(source, assets / filename)
    online_listing = {key: entry[key] for key in ('id', 'name', 'summary', 'version', 'sha256')}
    if 'experimental' in entry:
        online_listing['experimental'] = entry['experimental']
    online_listing['url'] = f'{base}/{filename}'
    result.append({'listing': online_listing, 'api': manifest['api'], 'minimumBuild': required_build})
# Removing a source folder never silently unlists a published version.
result.extend(old.values())
if not any(assets.iterdir()):
    sys.exit('No new plugin versions. Increase version in the relevant plugin.json files.')
(out / 'payload.json').write_text(json.dumps({'sequence': sequence, 'entries': result}, ensure_ascii=False), encoding='utf-8')
