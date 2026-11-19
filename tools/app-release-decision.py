#!/usr/bin/env python3
"""Decide whether a version is new enough to publish; latest private release is stdin."""
import json
import re
import sys


def version(value):
    if not re.fullmatch(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)', value):
        sys.exit('Use a version of the form 6.0.3')
    return tuple(map(int, value.split('.')))


candidate, build = sys.argv[1:]
new_version = version(candidate)
if not re.fullmatch(r'[1-9][0-9]*', build):
    sys.exit('Build number must be a positive integer')
pages = json.load(sys.stdin)
stable = (row for page in pages for row in page if not row['draft'] and not row['prerelease'])
latest = max(stable, key=lambda row: version(row['tag_name'].removeprefix('v')), default=None)
if latest:
    old_tag = latest['tag_name']
    old_version = version(old_tag.removeprefix('v'))
    match = re.search(r'^Build: ([1-9][0-9]*)$', latest.get('body') or '', re.MULTILINE)
    if match:
        old_build = int(match[1])
    elif old_tag == 'v6.0.2':  # First private release predates the machine-readable build line.
        old_build = 602
    else:
        sys.exit(f'Add a Build: line to the notes of the latest release ({old_tag})')
    if new_version == old_version and int(build) == old_build:
        print('false')
        sys.exit(0)
    if new_version <= old_version or int(build) <= old_build:
        sys.exit(f'Version and build must both increase from {old_tag} / {old_build}')
print('true')
