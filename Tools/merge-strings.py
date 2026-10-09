"""Resolve a Localizable.xcstrings merge: keep 'ours' text verbatim, insert theirs-only entries in sorted position."""
import json, subprocess, sys
path = sys.argv[1]
def show(rev):
    return subprocess.run(['git', 'show', f'{rev}:{path}'], capture_output=True, text=True, check=True).stdout
ours_text = show(':2'); theirs = json.loads(show(':3'))['strings']
ours = json.loads(ours_text)['strings']
conflicts = [k for k in theirs if k in ours and theirs[k] != ours[k]]
if conflicts: print('differing keys (kept ours):', conflicts)
s = ours_text
for key in sorted(k for k in theirs if k not in ours):
    block = json.dumps({key: theirs[key]}, ensure_ascii=False, indent=2, separators=(',', ' : '))
    lines = block.split('\n')[1:-1]
    entry = '\n'.join('  ' + l for l in lines) + ',\n'
    keys = list(json.loads(s)['strings'].keys())
    nxt = next((k for k in keys if k > key), None)
    anchor = '    ' + json.dumps(nxt, ensure_ascii=False) + ' : {\n'
    assert s.count(anchor) == 1, nxt
    s = s.replace(anchor, entry + anchor, 1)
merged = json.loads(s)['strings']
assert set(merged) == set(ours) | set(theirs)
open(path, 'w').write(s)
print('added', len(set(theirs) - set(ours)), 'entries')
