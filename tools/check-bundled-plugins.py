import hashlib
import json
import sys
from pathlib import Path

resources = Path(sys.argv[1]) / 'Contents/Resources'
catalog = json.loads((resources / 'PluginCatalog.json').read_text())
expected = {manifest.parent.name for manifest in Path('Plugins/Features').glob('*/plugin.json')
            if not manifest.parent.name.startswith(('.', '_'))}
assert expected and len(catalog) == len(expected) and {item['id'] for item in catalog} == expected
package_dir = resources / 'Plugins'
names = set()
for item in catalog:
    name = f"{item['id']}-{item['version']}.dzplugin"
    names.add(name)
    assert item['url'] == f'dengzai-bundled:/{name}'
    assert hashlib.sha256((package_dir / name).read_bytes()).hexdigest() == item['sha256']
assert {item.name for item in package_dir.iterdir()} == names
