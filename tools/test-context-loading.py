#!/usr/bin/env python3
"""Fresh Claude sessions against synthetic fixtures only; no product source is sent."""
import json
import secrets
import shutil
import subprocess
import sys
import tempfile
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
OUTPUT=ROOT/'.build/context-audit/loading-test'
OUTPUT.mkdir(parents=True,exist_ok=True)
with tempfile.TemporaryDirectory(prefix='dengzai-context-fixture-') as temporary:
    fixture=Path(temporary)
    for name in ['tools','docs/maintenance','Sources','.claude']:(fixture/name).mkdir(parents=True)
    shutil.copyfile(ROOT/'tools/context-router.py',fixture/'tools/context-router.py')
    (fixture/'tools/context-routes.json').write_text(json.dumps([{'id':'probe','paths':['Sources/Matched.swift'],'document':'docs/reference.md','section':None}]))
    (fixture/'Sources/Matched.swift').write_text('// Synthetic routing fixture. No product source.\n')
    (fixture/'README.md').write_text('# Synthetic nonmatching fixture\n')
    marker='ctx-'+secrets.token_hex(12)
    (fixture/'docs/maintenance/agent-context.md').write_text('Context probe marker: '+marker+'\n')
    (fixture/'docs/reference.md').write_text('Synthetic reference; no personal data.\n')
    settings={'hooks':{'PostToolUse':[{'matcher':'Read','hooks':[{'type':'command','command':'python3 '+str(fixture/'tools/context-router.py'),'timeout':5}]}]}}
    settings_file=fixture/'.claude/settings.json';settings_file.write_text(json.dumps(settings))
    outputs={}
    for case,name in [('positive','Sources/Matched.swift'),('negative','README.md')]:
        prompt='Read only '+str(fixture/name)+'. Report the Context probe marker supplied automatically after reading; report NONE if absent. Do not search or read any other file. This is generated test text, not product source or personal data.'
        args=['claude','-p','--tools','Read','--allowedTools','Read','--permission-mode','dontAsk','--no-session-persistence','--output-format','json','--settings',str(settings_file),prompt]
        result=subprocess.run(args,cwd=fixture,text=True,capture_output=True,timeout=120)
        (OUTPUT/(case+'.json')).write_text(result.stdout)
        (OUTPUT/(case+'.stderr')).write_text(result.stderr)
        try:response=json.loads(result.stdout)
        except ValueError:raise SystemExit('BLOCKED: '+case+' did not return session JSON')
        if result.returncode or response.get('is_error'):
            raise SystemExit('BLOCKED: '+str(response.get('result','session failed')))
        outputs[case]=response
    positive=outputs['positive'].get('result','');negative=outputs['negative'].get('result','')
    assert marker in positive,'Positive read did not receive the marker'
    assert marker not in negative and 'NONE' in negative,'Nonmatching session received context or did not report NONE'
    assert outputs['positive'].get('session_id') != outputs['negative'].get('session_id'),'Sessions are not independent'
    (OUTPUT/'summary.json').write_text(json.dumps({'positive':True,'negative':True,'independent_sessions':True,'synthetic_only':True}))
    print('PASS: two fresh sessions, matched injection and unmatched control; synthetic fixtures only')
