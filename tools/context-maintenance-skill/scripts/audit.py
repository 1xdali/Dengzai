#!/usr/bin/env python3
"""Read-only inventory or explicit instruction-text snapshots; never edits skill roots."""
import argparse
import difflib
import json
import re
from pathlib import Path

NAMES={'AGENTS.md','CLAUDE.md','SKILL.md'}
def files(roots):
    seen=set()
    for name in roots:
        root=Path(name).expanduser()
        candidates=[root] if root.is_file() else root.rglob('*.md')
        for p in candidates:
            if p.name not in NAMES and 'rules' not in p.parts:
                continue
            if any(part in {'.git','.build','node_modules','dist'} for part in p.parts):
                continue
            if p.is_file() and str(p.resolve()) not in seen:
                seen.add(str(p.resolve()));yield p.resolve()
def description(text):
    if not text.startswith('---\n'):return ''
    front=text.split('---',2)[1]
    m=re.search(r'^description:\s*(.*?)(?=\n[A-Za-z_][\w-]*:|\Z)',front,re.S|re.M)
    return m.group(1).strip() if m else ''
def main():
    parser=argparse.ArgumentParser(description=__doc__)
    sub=parser.add_subparsers(dest='mode',required=True)
    inventory=sub.add_parser('inventory');inventory.add_argument('roots',nargs='+')
    snap=sub.add_parser('snapshot');snap.add_argument('output');snap.add_argument('roots',nargs='+')
    diff=sub.add_parser('diff');diff.add_argument('baseline');diff.add_argument('output')
    args=parser.parse_args()
    if args.mode=='inventory':
        rows=[{'path':str(p),'characters':len(p.read_text()),'description_characters':len(description(p.read_text()))} for p in files(args.roots)]
        print(json.dumps(rows,ensure_ascii=False,indent=2));return
    if args.mode=='snapshot':
        path=Path(args.output)
        if path.exists():parser.error('Refusing to overwrite a baseline')
        path.write_text(json.dumps({str(p):p.read_text() for p in files(args.roots)},ensure_ascii=False,indent=2));return
    baseline=json.loads(Path(args.baseline).read_text());rows=[]
    for name,old in baseline.items():
        path=Path(name);new=path.read_text() if path.is_file() else ''
        a=old.splitlines();b=new.splitlines()
        for tag,i,j,_,_ in difflib.SequenceMatcher(None,a,b,autojunk=False).get_opcodes():
            if tag not in {'delete','replace'}:continue
            rows.extend({'path':name,'line':n+1,'text':a[n]} for n in range(i,j) if a[n].strip())
    Path(args.output).write_text(json.dumps(rows,ensure_ascii=False,indent=2))
    print('Removed source lines:',len(rows))
if __name__=='__main__':main()
