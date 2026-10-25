---
name: add-string
description: Add a user-visible string to the String Catalog in all nine languages without reformatting the catalog. Use whenever new UI text, a new loc("...") call or a new Text("...") literal needs a catalog key.
---

# Add a string

1. The English text is the key. Check it is not already there: `grep -c '"<key>" : {' Sources/KimlikTarayici/Resources/Localizable.xcstrings`. Reuse an existing key when the meaning is the same.
2. Write the seven translations yourself (tr, de, fr, es, it, nl, pl). Match the tone and the terms of nearby entries (for example "Scanner", "Resolution", "Color" are already translated; look them up with grep before choosing a word).
3. Run, quoting every value:
   `python3 Tools/add-string.py "<English key>" tr="..." de="..." fr="..." es="..." it="..." nl="..." pl="..."`
   For Info.plist texts add `--catalog Sources/KimlikTarayici/Resources/InfoPlist.xcstrings`.
4. `git diff --stat` on the catalog must show only insertions (about 48 lines per key). Anything else means the file was reformatted: restore it and report.
5. Run `swift Tools/check-strings.swift`; its last line must start with `OK`.

Never edit the catalog with a JSON dump of the whole file: it rewrites thousands of lines.
