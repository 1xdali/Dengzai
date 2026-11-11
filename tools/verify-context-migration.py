#!/usr/bin/env python3
"""Attach approved change IDs and exact surviving destinations to every removed line."""
import collections
import difflib
import json
from pathlib import Path
ROOT=Path(__file__).resolve().parent.parent
AUDIT=ROOT/'.build/context-audit/2026-11-11'
before=json.loads((AUDIT/'before.json').read_text())
existing=[ROOT/'AGENTS.md',ROOT/'README.md',*ROOT.joinpath('docs').rglob('*.md')]
for name in ['apple-design','experience-review']:
    existing.extend((Path.home()/'.codex/skills'/name).rglob('*.md'))
existing.extend((Path.home()/'.agents/skills/find-skills').rglob('*.md'))
existing.extend((Path.home()/'.claude/skills/experience-review').rglob('*.md'))
locations=collections.defaultdict(list)
for path in existing:
    for number,line in enumerate(path.read_text().splitlines(),1):
        if line.strip():locations[line].append({'path':str(path),'line':number})
rows=[]
for name,old in before.items():
    path=Path(name);new=path.read_text() if path.is_file() else ''
    for tag,a,b,_,_ in difflib.SequenceMatcher(None,old.splitlines(),new.splitlines(),autojunk=False).get_opcodes():
        if tag not in {'delete','replace'}:continue
        for index in range(a,b):
            text=old.splitlines()[index]
            if not text.strip():continue
            explicit=any(part.startswith(('binance-agentic-wallet','meme-rush','juyouci','answer-me-with-html','lark-','meegle')) for part in path.parts)
            if explicit:approval='USER-DELETE-2026-11-11';kind='deleted-capability'
            elif 'apple-design' in path.parts:approval='S8-S11';kind='moved' if locations[text] else 'rewritten'
            elif 'find-skills' in path.parts:
                approval='S13' if text=='This skill helps you discover and install skills from the open agent skills ecosystem.' else 'S12'
                kind='deleted-redundancy' if approval=='S13' else ('moved' if locations[text] else 'rewritten')
            elif 'experience-review' in path.parts:approval='S15';kind='moved' if locations[text] else 'split-to-reference'
            elif path.name=='usage.md':approval='D1-D4';kind='moved' if locations[text] else 'rewritten'
            elif path.name in ['flight-map.md','flight-motion.md','focus-flight-research.md']:approval='D6-D7';kind='moved'
            elif path.name in ['resource-review.md','performance-review.md']:approval='D5';kind='moved'
            elif path.name=='architecture.md':approval='D8-D9';kind='moved' if locations[text] else 'corrected-with-original-archived'
            elif path.name=='release.md':approval='D9';kind='link-update'
            else:raise AssertionError('Unmapped deletion: '+name+':'+str(index+1))
            if kind=='moved':assert locations[text],name+':'+str(index+1)
            rows.append({'path':name,'line':index+1,'text':text,'approval':approval,'classification':kind,'survives_at':locations[text] if not explicit else []})
(AUDIT/'line-ledger.json').write_text(json.dumps(rows,ensure_ascii=False,indent=2))
summary=dict(collections.Counter(row['classification'] for row in rows))
(AUDIT/'line-summary.json').write_text(json.dumps(summary,ensure_ascii=False,indent=2))
print(json.dumps(summary,ensure_ascii=False));print('PASS: every disappeared source line has an approved ID')
