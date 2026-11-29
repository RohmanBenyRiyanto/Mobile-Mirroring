#!/usr/bin/env python3
"""Website translations.

  scripts/site-i18n.py extract            numbered English strings -> i18n-src (stdout)
  scripts/site-i18n.py build              website/i18n/<code>.tsv -> website/assets/i18n/<code>.json
  scripts/site-i18n.py check              lists strings missing from each language
  scripts/site-i18n.py snapshot           remembers the English text the numbers refer to (website/i18n/source.tsv)

build refuses to run when the English text of the page no longer matches that snapshot, so a
translation can never end up attached to a different sentence.

Source strings are the English text of the page (spans with lang="en", the
data-label-en and data-ph-en attributes, and the t('id','en') calls in site.js).
Each i18n/<code>.tsv line is: number<TAB>translation.
"""
import json, re, sys, pathlib

ROOT = pathlib.Path(__file__).resolve().parent.parent
WEB = ROOT / "website"
TSV = ROOT / "website" / "i18n"
LANGS = ["es", "fr", "de", "pt", "zh", "ja", "ko", "ru", "tr", "it", "vi"]


def source():
    html = (WEB / "index.html").read_text()
    js = (WEB / "assets/js/site.js").read_text() + (WEB / "assets/js/releases.js").read_text()
    out = []
    def add(s):
        s = s.replace("\\'", "'")
        if s not in out:
            out.append(s)
    for m in re.finditer(r'<span lang="en">(.*?)</span>(?=<|\s|$)', html, flags=re.S):
        add(m.group(1))
    for m in re.finditer(r'data-(?:label|ph)-en="([^"]*)"', html):
        add(m.group(1))
    for m in re.finditer(r"""\bt\('((?:[^'\\]|\\.)*)',\s*'((?:[^'\\]|\\.)*)'\)""", js):
        add(m.group(2))
    return out


def load(code):
    path = TSV / f"{code}.tsv"
    table = {}
    if path.exists():
        for line in path.read_text().splitlines():
            if "\t" in line:
                n, tr = line.split("\t", 1)
                table[int(n)] = tr
    return table


def main():
    cmd = sys.argv[1] if len(sys.argv) > 1 else "check"
    src = source()
    if cmd == "extract":
        for i, s in enumerate(src):
            print(f"{i}\t{s}")
    elif cmd == "snapshot":
        TSV.mkdir(exist_ok=True)
        (TSV / "source.tsv").write_text("".join(f"{i}\t{t}\n" for i, t in enumerate(src)))
        print("snapshot of", len(src), "strings")
    elif cmd == "build":
        snap = TSV / "source.tsv"
        recorded = snap.read_text() if snap.exists() else None
        if recorded != "".join(f"{i}\t{t}\n" for i, t in enumerate(src)):
            sys.exit("The English text of the page changed since the translations were written. "
                     "Update website/i18n/*.tsv for the changed strings, then run: site-i18n.py snapshot")
        (WEB / "assets/i18n").mkdir(parents=True, exist_ok=True)
        for code in LANGS:
            table = load(code)
            data = {src[i]: tr for i, tr in table.items() if i < len(src) and tr.strip()}
            (WEB / f"assets/i18n/{code}.json").write_text(json.dumps(data, ensure_ascii=False, separators=(",", ":")))
            print(code, len(data), "of", len(src))
    else:
        for code in LANGS:
            table = load(code)
            missing = [i for i in range(len(src)) if i not in table]
            print(code, "missing", len(missing), missing[:10])


main()
