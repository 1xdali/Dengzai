#!/usr/bin/env python3
"""Validate route globs, references, hook scope and repeat-injection behavior."""
import importlib.util
import json
import tempfile
from pathlib import Path
root=Path(__file__).resolve().parent.parent
spec=importlib.util.spec_from_file_location('context_router',root/'tools/context-router.py')
module=importlib.util.module_from_spec(spec);spec.loader.exec_module(module)
routes=json.loads((root/'tools/context-routes.json').read_text())
for route in routes:
    for pattern in route['paths']:
        assert list(root.glob(pattern)), 'Unmatched path glob: '+pattern
    doc=root/route['document']
    assert doc.is_file(),str(doc)
    module.section(doc.read_text(),route['section'])
with tempfile.TemporaryDirectory() as temp:
    state=Path(temp)
    positive={'session_id':'positive','tool_name':'Read','tool_input':{'file_path':str(root/'Sources/Integrations/Notes/NotionClient.swift')}}
    first=module.route(positive,state)
    assert '资料：docs/reference/integrations.md' in first['hookSpecificOutput']['additionalContext']
    for name,reference in [('Sources/Plugins/FeaturePluginSession.swift','docs/reference/plugin-development.md'),('tools/verify-preview.sh','docs/release.md')]:
        event={'session_id':'positive','tool_name':'Read','tool_input':{'file_path':str(root/name)}}
        assert '资料：'+reference in module.route(event,state)['hookSpecificOutput']['additionalContext']
    assert module.route(positive,state)=={}, 'Repeated injection'
    for name in ['README.md','Tests/NotionTargetTests.swift']:
        assert module.route({'session_id':'negative','tool_name':'Read','tool_input':{'file_path':str(root/name)}},state)=={}
    assert module.route({'session_id':'negative','tool_name':'Read','tool_input':{'file_path':'/tmp/outside.swift'}},state)=={}
assert not (root/'CLAUDE.md').exists()
print('PASS: all route globs match files, source sections exist, injection is scoped and deduplicated; no root CLAUDE.md')
