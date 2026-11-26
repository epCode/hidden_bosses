#!/usr/bin/env python3
"""Rebuilds locale/template.txt from every S("...") call in the mod."""

import os
import re

ROOT = os.path.dirname(os.path.dirname(os.path.abspath(__file__)))
DOMAIN = "mcla_hidden_bosses"
CALL = re.compile(r'\bS\(\s*"((?:[^"\\]|\\.)*)"')


def main():
    seen = []
    for base, _, files in sorted(os.walk(ROOT)):
        if "/tests" in base or "/.git" in base:
            continue
        for name in sorted(files):
            if name.endswith(".lua"):
                with open(os.path.join(base, name), encoding="utf-8") as f:
                    for m in CALL.finditer(f.read()):
                        text = m.group(1).encode().decode("unicode_escape")
                        if text not in seen:
                            seen.append(text)
    os.makedirs(os.path.join(ROOT, "locale"), exist_ok=True)
    out = os.path.join(ROOT, "locale", "template.txt")
    with open(out, "w", encoding="utf-8") as f:
        f.write("# textdomain: %s\n" % DOMAIN)
        for text in seen:
            esc = text.replace("@", "@@").replace("=", "@=").replace("\n", "@n")
            esc = re.sub(r"@@(\d)", r"@\1", esc)
            f.write(esc + "=\n")
    print("wrote %d strings to %s" % (len(seen), out))


if __name__ == "__main__":
    main()
