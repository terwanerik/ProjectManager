#!/usr/bin/env python3
"""Collects String(localized: "Key", defaultValue: "Value") from the app
sources into Sources/Resources/Localizable.xcstrings (English). Keeps existing
non-English translations. Fails on one key with two different values."""
import json, pathlib, re, sys

ROOT = pathlib.Path(__file__).resolve().parent.parent
PAT = re.compile(
    r'localized:\s*"((?:[^"\\]|\\.)+)"\s*,\s*defaultValue:\s*"(?!"")((?:[^"\\]|\\.)*)"',
    re.S)

def unescape(s):
    return s.encode().decode('unicode_escape').encode('latin1').decode()

_WORDS = 'count|number|attempt|minutes|seconds|limit|total|index|issue|pr|code|workflows|pullRequest|status'
_CAP = '|'.join(w[0].upper() + w[1:] for w in _WORDS.split('|'))
# A whole lowercase word (not the tail of "account"), or a camelCase tail
# such as "issueCount".
INTLIKE = re.compile(
    rf'(?:(?<![A-Za-z])(?:{_WORDS})|(?:{_CAP}))'
    r'\s*\)?$')

def specifiers(v):
    """`\\(expr)` -> %lld for count-like expressions, else %@;
    positional when there are several."""
    exprs = re.findall(r'\\\((.*?)\)(?=[^)]*$|[ ·.,:a-zA-Z%])', v)
    parts = re.split(r'\\\((?:[^()]|\([^()]*\))*\)', v)
    out = parts[0]
    n = len(parts) - 1
    for i in range(n):
        m = re.search(r'\\\(((?:[^()]|\([^()]*\))*)\)', v)
        expr = m.group(1)
        v = v[m.end():]
        spec = 'lld' if INTLIKE.search(expr.strip()) else '@'
        out += (f'%{i+1}${spec}' if n > 1 else f'%{spec}') + parts[i + 1]
    return out

MULTI = re.compile(
    r'localized:\s*"((?:[^"\\]|\\.)+)"\s*,\s*defaultValue:\s*"""\n(.*?)\n\s*"""',
    re.S)

def multiline(body):
    lines = [l.strip() for l in body.split("\n")]
    out = ""
    for l in lines:
        if l.endswith("\\"):
            out += l[:-1]
        else:
            out += l + "\n"
    return out[:-1] if out.endswith("\n") else out

# Keys whose count picks a plural form: key -> the English "one" form.
# The defaultValue in code is the "other" form; the catalog gets both as
# plural variations, so String(localized:) picks by the count at runtime.
PLURALS = {
    "Setup.Summary.Missing": "%lld required item needs attention.",
}

def unit(value):
    return {"stringUnit": {"state": "translated", "value": value}}

found, clash = {}, []
for f in (ROOT / "Sources").rglob("*.swift"):
    if True:
        text = f.read_text()
        pairs = PAT.findall(text) + [
            (k, multiline(b)) for k, b in MULTI.findall(text)]
        for k, v in pairs:
            if '\\(' in v:
                v = specifiers(v)
                print(f"interp {k}: {v}")
            v = unescape(v)
            if k in found and found[k] != v:
                clash.append(f"{k}: {found[k]!r} vs {v!r}")
            found[k] = v

path = ROOT / "Sources/Resources/Localizable.xcstrings"
cat = json.loads(path.read_text())
old = cat.get("strings", {})
strings = {}
for k in sorted(found):
    entry = old.get(k, {})
    locs = entry.get("localizations", {})
    if k in PLURALS:
        locs["en"] = {"variations": {"plural": {
            "one": unit(PLURALS[k]), "other": unit(found[k])}}}
    else:
        locs["en"] = unit(found[k])
    entry["localizations"] = locs
    entry["extractionState"] = "manual"
    strings[k] = entry
cat["strings"] = strings
path.write_text(json.dumps(cat, indent=2, ensure_ascii=False) + "\n")
print(f"{len(strings)} strings")
for k in sorted(set(PLURALS) - set(found)):
    clash.append(f"{k}: in PLURALS but not in the sources")
for c in clash:
    print("CONFLICT:", c, file=sys.stderr)
sys.exit(1 if clash else 0)
