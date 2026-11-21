#!/usr/bin/env python3
"""Decide whether to publish using the private release history on stdin."""
import json
import re
import sys


def version(value):
    if not re.fullmatch(r'(0|[1-9][0-9]*)\.(0|[1-9][0-9]*)(\.(0|[1-9][0-9]*))?', value):
        sys.exit('Use a version of the form 1.0 or 1.0.1')
    major, minor, *patch = map(int, value.split('.'))
    return major, minor, patch[0] if patch else 0


def release_build(row):
    tag = row['tag_name']
    match = re.search(r'^Build: ([1-9][0-9]*)$', row.get('body') or '', re.MULTILINE)
    if match:
        return int(match[1])
    if tag == 'v6.0.2':  # First private release predates the machine-readable build line.
        return 602
    sys.exit(f'Add a Build: line to the notes of {tag}')


candidate, build = sys.argv[1:]
new_version = version(candidate)
if not re.fullmatch(r'[1-9][0-9]*', build):
    sys.exit('Build number must be a positive integer')
pages = json.load(sys.stdin)
releases = [row for page in pages for row in page]
stable = [(release_build(row), row['tag_name'])
          for row in releases if not row['draft'] and not row['prerelease']]
if stable:
    old_build, old_tag = max(stable)
    old_version = version(old_tag.removeprefix('v'))
    if f'v{candidate}' == old_tag and int(build) == old_build:
        print('false')
        sys.exit(0)
    resets_to_one = old_tag == 'v6.0.3' and candidate == '1.0'
    if int(build) <= old_build or (new_version <= old_version and not resets_to_one):
        sys.exit(f'Version and build must both increase from {old_tag} / {old_build}')
if any(row['tag_name'] == f'v{candidate}' for row in releases):
    sys.exit(f'Release v{candidate} already exists')
print('true')
