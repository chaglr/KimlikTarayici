"""Add one key to a String Catalog in all languages without reformatting the rest of the file.

Usage: python3 Tools/add-string.py "English key" tr="..." de="..." fr="..." es="..." it="..." nl="..." pl="..."
       [--catalog Sources/KimlikTarayici/Resources/InfoPlist.xcstrings]
The English text is the key itself. Inserts the entry in sorted position the way Xcode writes it, like merge-strings.py.
"""
import json, sys

LANGUAGES = ['tr', 'de', 'fr', 'es', 'it', 'nl', 'pl']
args = sys.argv[1:]
path = 'Sources/KimlikTarayici/Resources/Localizable.xcstrings'
if '--catalog' in args:
    i = args.index('--catalog')
    path = args[i + 1]
    del args[i:i + 2]
if not args:
    sys.exit(__doc__)
key, pairs = args[0], dict(a.split('=', 1) for a in args[1:])
missing = [l for l in LANGUAGES if not pairs.get(l)]
if missing:
    sys.exit(f'missing translations: {", ".join(missing)}')

text = open(path).read()
strings = json.loads(text)['strings']
if key in strings:
    sys.exit(f'already in the catalog: {key!r}')

entry = {'extractionState': 'manual', 'generatesSymbol': False, 'localizations': {
    l: {'stringUnit': {'state': 'translated', 'value': pairs[l]}} for l in LANGUAGES}}
block = json.dumps({key: entry}, ensure_ascii=False, indent=2, separators=(',', ' : '))
lines = '\n'.join('  ' + l for l in block.split('\n')[1:-1])
nxt = next((k for k in strings if k > key), None)
if nxt is None:
    # The last entry: it goes after the current last one, which then needs a comma.
    anchor = '\n  },\n  "version"'
    assert text.count(anchor) == 1
    text = text.replace(anchor, ',\n' + lines + anchor, 1)
else:
    anchor = '    ' + json.dumps(nxt, ensure_ascii=False) + ' : {\n'
    assert text.count(anchor) == 1, nxt
    text = text.replace(anchor, lines + ',\n' + anchor, 1)
assert json.loads(text)['strings'][key] == entry
open(path, 'w').write(text)
print(f'added {key!r} to {path}')
