#!/usr/bin/env python3
"""Before building: does the robot look for things that exist?

- Every text it looks for, t("…"), must be in Culla's catalog, translated.
- Every identifier it looks for must be in the app's code.
- It may only open «Culla pruebas», and look at the iPhone's Home Screen and
  Settings. Never the real Culla, never Photos, never another permission.
- Culla has no spinning wheels: what loads shows its shape in grey (Skeleton.swift).

Usage: check.py <repo root>
"""

import json
import re
import sys
from pathlib import Path

LANGUAGES = ["es", "de", "fr", "it", "ja", "pt-BR", "zh-Hans"]
APPS = {"SandboxCase.bundleIdentifier", '"agu.culla.pruebas"', '"com.apple.springboard"', '"com.apple.Preferences"'}
# These would change something on the iPhone itself.
FORBIDDEN = ["resetAuthorizationStatus", "XCUIDevice.shared.appearance", "voiceOverService", "XCUIApplication()"]


def problems(repo):
    robot = {f: f.read_text() for f in sorted((repo / "CullaUITests").rglob("*.swift"))}
    code = "\n".join(f.read_text() for f in (repo / "culla").rglob("*.swift"))
    strings = json.loads((repo / "culla/Localizable.xcstrings").read_text())["strings"]
    texts = 0

    for file, source in robot.items():
        source = re.sub(r"^\s*//.*$", "", source, flags=re.M)

        # The texts asked for by name, and the lists of them.
        keys = re.findall(r'\bt\("((?:[^"\\]|\\.)*)"', source)
        for found in re.findall(r'\[((?:"[^"]*",?\s*)+)\]\.\w+(?:\(where:)? ?\{[^}\n]*\bt\(\$0', source):
            keys += re.findall(r'"([^"]*)"', found)
        for name in set(re.findall(r"\bt\((\w+)\[", source)):
            for found in re.findall(rf"let {name} = \[(.*?)\]", source, flags=re.S):
                keys += re.findall(r'"([^"]*)"', found)
        for key in dict.fromkeys(k.replace('\\"', '"') for k in keys):
            texts += 1
            if key not in strings:
                yield f"{file.name}: «{key}» isn't in the catalog"
                continue
            translations = strings[key].get("localizations", {})
            missing = [l for l in LANGUAGES if not translations.get(l)]
            if missing:
                yield f"{file.name}: «{key}» isn't translated to {', '.join(missing)}"

        for identifier in set(re.findall(r'"((?:home|swipe|galleries|trash|sandbox)\.[A-Za-z.]+)', source)):
            if f'"{identifier}' not in code:
                yield f"{file.name}: nothing in Culla is called {identifier}"

        for app in re.findall(r"bundleIdentifier: ?([^)\s]+)", source) + re.findall(r"bundleIdentifier = (\S+)", source):
            if app not in APPS:
                yield f"{file.name}: it would open {app}"
        for word in FORBIDDEN:
            if word in source:
                yield f"{file.name}: it uses {word}"

    for file in sorted((repo / "culla").rglob("*.swift")):
        source = re.sub(r"//.*$", "", file.read_text(), flags=re.M)
        if re.search(r"\bProgressView\((?!value)|UIActivityIndicatorView", source):
            yield f"{file.name}: it has a spinning wheel. Use a skeleton (Helpers/Skeleton.swift)"

    print(f"   {texts} texts and their translations looked up")


if __name__ == "__main__":
    found = list(problems(Path(sys.argv[1])))
    for problem in found:
        print(f"   ❌ {problem}")
    sys.exit(1 if found else 0)
