#!/usr/bin/env python3
"""Claude PostToolUse(Read): inject a matching reference once per session."""
import fnmatch
import hashlib
import json
import re
import sys
from pathlib import Path

ROOT=Path(__file__).resolve().parent.parent

def section(text,heading):
    if heading is None:
        return text
    start=text.find(heading+'\n')
    if start < 0:
        raise ValueError('Missing section: '+heading)
    end=text.find('\n## ',start+len(heading))
    return text[start:] if end < 0 else text[start:end]

def route(event,state_root=None):
    if event.get('tool_name')!='Read' or event.get('tool_response',{}).get('error'):
        return {}
    name=event.get('tool_input',{}).get('file_path','')
    path=Path(name)
    try:
        relative=path.resolve().relative_to(ROOT).as_posix()
    except ValueError:
        return {}
    routes=json.loads((ROOT/'tools/context-routes.json').read_text())
    matches=[item for item in routes if any(fnmatch.fnmatchcase(relative,p) for p in item['paths'])]
    if not matches:
        return {}
    sid=event.get('session_id','')
    if not isinstance(sid,str) or not re.fullmatch(r'[a-zA-Z0-9_-]{1,128}',sid):
        return {}
    state_dir=state_root or ROOT/'.build/context-router'
    state_dir.mkdir(parents=True,exist_ok=True)
    state_file=state_dir/(sid+'.json')
    seen=set(json.loads(state_file.read_text())) if state_file.exists() else set()
    fragments=[]
    for item in matches:
        text=section((ROOT/item['document']).read_text(),item['section'])
        signature=item['id']+':'+hashlib.sha256(text.encode()).hexdigest()
        if signature in seen:
            continue
        fragments.append('资料：'+item['document']+'\n'+text)
        seen.add(signature)
    if not fragments:
        return {}
    state_file.write_text(json.dumps(sorted(seen)))
    context=(ROOT/'docs/maintenance/agent-context.md').read_text()+'\n\n'+'\n\n'.join(fragments)
    return {'hookSpecificOutput':{'hookEventName':'PostToolUse','additionalContext':context}}

if __name__=='__main__':
    try:
        print(json.dumps(route(json.load(sys.stdin)),ensure_ascii=False))
    except (OSError,ValueError,TypeError,AttributeError) as error:
        # Optional context routing must not prevent reading a file.
        print('context-router: '+str(error),file=sys.stderr)
        print('{}')
