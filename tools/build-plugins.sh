#!/bin/zsh
# Builds every plugin declared by Plugins/Features/<id>/plugin.json (directories starting with "_" are skipped),
# then writes .build/plugins/packages/<id>-<version>.dzplugin and .build/plugins/PluginCatalog.json.
set -eu
cd "${0:A:h:h}"
mkdir -p .build/plugins .build/plugins/packages
python3 - <<'PY'
import json,base64,hashlib,os,re,subprocess
from pathlib import Path

common=['-Osize','-whole-module-optimization','-parse-as-library','-target','arm64-apple-macos13.0','-module-cache-path','.build/clang','-Xlinker','-dead_strip']
required={'id','name','summary','version','api','sources'}
manifests=[]
for folder in sorted(Path('Plugins/Features').iterdir()):
    if not folder.is_dir() or folder.name.startswith(('_','.')):continue
    path=folder/'plugin.json'
    if not path.exists():continue
    manifest=json.loads(path.read_text())
    missing=required-manifest.keys()
    if missing:raise SystemExit(f'{path}: missing {sorted(missing)}')
    if manifest['id']!=folder.name or not re.fullmatch(r'[a-z][a-z0-9-]{1,31}',manifest['id']):
        raise SystemExit(f'{path}: id must equal the directory name and use lowercase letters, digits or "-"')
    if manifest['api']!=1:raise SystemExit(f'{path}: unsupported api {manifest["api"]}')
    if not re.fullmatch(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)',manifest['version']):
        raise SystemExit(f'{path}: invalid three-part plugin version')
    if 'experimental' in manifest and type(manifest['experimental']) is not bool:
        raise SystemExit(f'{path}: experimental must be a boolean')
    for source in manifest['sources']:
        if not Path(source).is_file():raise SystemExit(f'{path}: source not found: {source}')
    manifests.append(manifest)
if not manifests:raise SystemExit('No plugin manifests found under Plugins/Features')
manifests.sort(key=lambda m:(m.get('order',1000),m['id']))

identity=os.environ.get('DENGZAI_SIGNING_IDENTITY') or '-'
for m in manifests:
    output='.build/plugins/'+m['id']
    defines=[flag for name in m.get('defines',[]) for flag in ('-D',name)]
    subprocess.run(['swiftc',*common,*defines,*m['sources'],'-o',output],check=True)
    subprocess.run(['xcrun','strip','-S','-x',output],check=True)
for m in manifests:
    subprocess.run(['codesign','--force','--options','runtime','--sign',identity,'.build/plugins/'+m['id']],check=True)

catalog=[]
package_dir=Path('.build/plugins/packages')
current_packages=set()
for m in manifests:
    identifier,version=m['id'],m['version']
    payload={'id':identifier,'version':version,'api':m['api'],'executable':base64.b64encode(Path('.build/plugins/'+identifier).read_bytes()).decode()}
    package=package_dir/f'{identifier}-{version}.dzplugin'
    package.write_text(json.dumps(payload,separators=(',',':')))
    current_packages.add(package.name)
    url='dengzai-bundled:/'+package.name
    catalog.append({'id':identifier,'name':m['name'],'summary':m['summary'],'version':version,'url':url,'sha256':hashlib.sha256(package.read_bytes()).hexdigest()})
    if 'experimental' in m:catalog[-1]['experimental']=m['experimental']
Path('.build/plugins/PluginCatalog.json').write_text(json.dumps(catalog,ensure_ascii=False))
# Prune previous build artifacts only after every current package and the catalog are written.
for package in package_dir.glob('*.dzplugin'):
    if package.name not in current_packages and package.is_file():
        package.unlink()
print('Built plugins: '+', '.join(m['id'] for m in manifests))
PY
