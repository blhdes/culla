"""What a run of the robot left, by box of the test list.

A box is C4.12: section 4, twelfth box. C10.Q5.2: section 10, Part Q5, second
box. They go by position, so boxes in the list can't be moved or taken out.

A check is {"id", "title", "status", "note", "test"}, as the robot writes it
down (CullaUITests/SandboxCase.swift).
"""

import json
import re
import subprocess
from pathlib import Path

from recording import cut

CHECKS = Path(__file__).resolve().parents[2] / "CullaUITests/Checks"
WRITTEN = re.compile(r"^(checks|moments)__")
PICTURE = re.compile(r"^(C\d+(?:\.\w+)+|lost)__(.+)$")
# Xcode puts «_0_<UUID>» into each name, before what it takes for its extension. In
# «C4.6__after» that's «.6__after»: it comes out as «C4_0_<UUID>.6__after.png».
ADDED = re.compile(r"_\d+_[0-9A-Fa-f]{8}(?:-[0-9A-Fa-f]{4}){3}-[0-9A-Fa-f]{12}")


def read_checklist(path):
    """The boxes of the list, in order: {"C4.12": (mark, text, heading)}."""
    boxes, section, part, count, heading = {}, None, None, 0, ""
    if not path.exists():
        print(f"   the test list isn't at {path}: the report goes without its texts")
        return boxes
    for line in path.read_text().splitlines():
        if line.startswith("## "):
            found = re.match(r"## (\d+)\.", line)
            section, part, count = found[1] if found else None, None, 0
            heading = line[3:]
        elif section == "10" and (found := re.match(r"\*\*(?:Part (\w+)|Fix)", line)):
            part, count, heading = found[1] or "Fix", 0, line.split("**")[1]
        elif section and (found := re.match(r"\s*- \[.\] (\S+) (.*)", line)):
            count += 1
            boxes[".".join(filter(None, [f"C{section}", part, str(count)]))] = (found[1], found[2], heading)
    return boxes


def shrink(source, target):
    """A smaller copy: a whole screen weighs megabytes, and there are over a hundred."""
    made = subprocess.run(["sips", "-s", "format", "jpeg", "-Z", "1300", source, "--out", target], capture_output=True, text=True)
    if made.returncode:
        print(f"   couldn't read the picture {source.name}: {made.stderr.strip()}")


def read_attachments(run):
    """The checks of each test, and the pictures of each box."""
    written, pictures = {}, {}
    folder = run / "attachments"
    if not (folder / "manifest.json").exists():
        return written, pictures
    shots = run / "pictures"
    shots.mkdir(exist_ok=True)
    made = set()
    for test in json.loads((folder / "manifest.json").read_text()):
        name = test["testIdentifier"].removesuffix("()")
        items, moments, last_seen = test.get("attachments", []), [], []
        for item in items:
            source = folder / item["exportedFileName"]
            title = re.sub(r"\.(?:png|jpe?g|heic|json)$", "", ADDED.sub("", item["suggestedHumanReadableName"]))
            if found := WRITTEN.match(title):
                things = json.loads(source.read_text())
                if found[1] == "moments":
                    moments += things
                else:
                    written.setdefault(name, []).extend(check | {"test": name} for check in things)
            elif found := PICTURE.match(title):
                stem = re.sub(r"[^\w.-]+", "-", f"{found[1]}__{found[2]}__{name}")[:120]
                # Two of the same name in one test: both stay.
                file = next(file for n in range(1, 999) if (file := shots / f"{stem}{f'-{n}' if n > 1 else ''}.jpg").name not in made)
                made.add(file.name)
                shrink(source, file)
                if found[1] == "lost":
                    last_seen.append((found[2], file.name))
                else:
                    pictures.setdefault(found[1], []).append((found[2], file.name))
        for moment, file in cut(folder, items, moments, shots, name):
            pictures.setdefault(moment["id"], []).append((moment["name"], file))
        # What was in front when the robot stopped goes with the boxes it didn't get to.
        for check in written.get(name, []):
            if check["status"] == "lost":
                pictures.setdefault(check["id"], []).extend(last_seen)
    return written, pictures


def read_troubles(run):
    """Why Xcode says that each test stopped, for those that did."""
    troubles = {}

    def look(node):
        if node["nodeType"] == "Test Case" and node.get("result") == "Failed":
            told = [child["name"] for child in node.get("children", []) if child["nodeType"] == "Failure Message"]
            troubles[node["nodeIdentifier"].removesuffix("()")] = told[0] if told else "Xcode doesn't say why"
        for child in node.get("children", []):
            look(child)

    if (run / "tests.json").exists():
        for node in json.loads((run / "tests.json").read_text())["testNodes"]:
            look(node)
    return troubles


def not_reached(run, written, troubles):
    """What the robot couldn't say itself: the boxes of the tests that iOS or
    Xcode cut short or never ran, and the ones left halfway when a test stopped.
    Without this they'd be missing from the page, or look finished."""
    asked = run / "wanted.txt"
    wanted = set(asked.read_text().split()) if asked.exists() else set()

    def boxes(source, words):
        return dict.fromkeys(box for call in re.findall(rf"\b(?:{words})\(([^\n]*)", source) for box in re.findall(r'"(C\d[\w.]+)"', call))

    for file in sorted(CHECKS.glob("S*.swift")):
        pieces = re.split(r"\n    (?=(?:private )?func )", file.read_text())
        shared = [box for piece in pieces if not piece.startswith("func test") for box in boxes(piece, "covers")]
        for piece in pieces:
            found = re.match(r"func (test\w+)\(\)", piece)
            name = f"{file.stem}/{found[1]}" if found else ""
            if name and name not in written and {file.stem, name} & wanted:
                why = troubles.get(name, "it never ran")
                for box in boxes(piece, "covers") or shared:
                    yield {"id": box, "title": "Its test left nothing", "status": "lost", "note": f"{name}: {why}", "test": name}
            elif name in written and name in troubles:
                done = [check for check in written[name] if check["status"] != "lost"]
                last = done[-1]["title"] if done else ""
                # Only what comes after the last thing it wrote down, if that can be found.
                rest = piece.split(last, 1)[1] if last and last in piece else piece
                for box in boxes(rest, "check|note|audit") or {}:
                    if any(check["id"] == box for check in done):
                        yield {"id": box, "title": "The robot stopped before the rest of this one", "status": "lost", "note": troubles[name], "test": name}
