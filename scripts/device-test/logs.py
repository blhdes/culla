"""What Culla writes down while it works (culla/Helpers/DeviceTestLog.swift).

Some boxes of the test list are answered by those lines, not by the screen.
"""

import html
import re
from datetime import datetime

# «Opened again»: only what comes after the test's second launch.
AGAIN = r"(?s)── launch .*── launch .*"
WHOLE_SCAN = r"full scan \((?!no bookmark yet)"

# The box, what it means, its test, the lines there must be, and the ones there mustn't.
BOXES = [
    ("C10.C.1", "A first launch goes through everything once", "S10_Cleanup/test1", [r"full scan \(no bookmark yet\): \d+ photos checked"], []),
    ("C10.C.2", "Sorting goes by Photos' own history, without another full scan", "S10_Cleanup/test1", [r"library change #\d+", r"no deletions since last check"], [WHOLE_SCAN]),
    ("C10.C.4", "… and Culla forgets it", "S10_Cleanup/test2", [r"[1-9]\d* photos gone \(.*\), [1-9]\d* records removed"], []),
    # Emptying the trash already forgot it, so there's nothing left to remove.
    ("C10.C.5", "… and Culla had already forgotten it", "S10_Cleanup/test2", [r"(?s)photos gone .*[1-9]\d* photos gone \(.*\), 0 records removed"], []),
    ("C10.C.6", "Closed and opened again: no full scan", "S03_Home/test1", [AGAIN + "no deletions since last check"], [WHOLE_SCAN]),
    ("C10.B.1", "How long 60,000 photos take", "S02_Import/test4", [r"12 albums, 60000 photos in .*"], []),
    ("C10.B.2", "60,000 photos: iOS lets the import go on outside Culla", "S02_Import/test4", [r"background task submitted", r"background task started"], []),
    ("C10.B.2", "A small import doesn't need that", "S02_Import/test2", [r"\d+ albums, \d+ photos in .*"], [r"background task"]),
    ("C10.B.4", "iOS is told it ended well", "S02_Import/test3", [r"background task completed, success: true"], []),
    ("C10.V.2", "The other eight photos of that hour are looked at", "S07_Duplicates/test1", [r"scanned 8 neighbours \(0 cached\) in [\d.]+s"], []),
    ("C10.V.5", "Another photo of the same burst: almost nothing is looked at twice", "S07_Duplicates/test4", [r"scanned 8 neighbours \([5-8] cached\) in [\d.]+s"], []),
    ("C10.F.4", "Every photo's size is known", "S08_Insights/test2", [r"measured 150 photos: .* 0 unknown, in [\d.]+s"], []),
    ("C10.Q.8", "The labels are kept from one launch to the next", "S10_Clutter/test6", [AGAIN + r"loaded [1-9]\d* cached scores"], []),
    ("C10.Q5.9", "Leaving halfway stops the search", "S10_Clutter/test6", [r"clutter deck closed: checked \d+ of \d+.*"], []),
    ("C10.Q5.11", "The search got to the last photo", "S10_Clutter/test5", [r"clutter deck: checked \d+.*"], []),
]

# What's worth copying from the real Culla in Debug, part by part.
PARTS = [
    ("Freed space", "[storage]", 6), ("Duplicates", "[dupes]", 40), ("Clutter", "[quality]", 60), ("Cleanup", "[cleanup]", 16),
    ("Import", "[import]", 10), ("Gallery suggestion", "[suggest]", 24), ("Video highlights", "[video]", 24),
    ("Shared album", "[shared]", 20), ("Star ratings", "[rating]", 14),
]


def by_test(file, since):
    """The run's part of the log, one piece for each test: {"S04_Deck/test1_…": lines}."""
    pieces = {}
    for launch in re.split(r"(?=── launch )", file.read_text(errors="replace")):
        when = re.match(r"── launch (\S+) ──", launch)
        # Each time the robot opens the app, it says which test it's for.
        test = re.search(r"\[sandbox\] ── .*?(\w+) (test\w+)\]", launch)
        if when and test and (not since or datetime.fromisoformat(when[1].replace("Z", "+00:00")) >= since):
            name = f"{test[1]}/{test[2]}"
            pieces[name] = pieces.get(name, "") + launch
    return pieces


def from_the_robot(file, since, written, troubles):
    """The checks that the log answers, for the tests that wrote something down."""
    if not written:
        return
    if not file.exists():
        print("   without the test app's log, the boxes that it answers are missing")
        return
    pieces = by_test(file, since)
    for box, title, test, wanted, unwanted in BOXES:
        name = next((name for name in written if name.startswith(test)), None)
        if not name:
            continue
        check = {"id": box, "title": title, "test": name}
        if all(done["status"] == "skip" for done in written[name]):
            yield check | {"status": "skip", "note": written[name][0]["note"]}
            continue
        text = pieces.get(name, "")
        found = {line: re.search(line, text) for line in wanted}
        extra = [match[0] for line in unwanted if (match := re.search(line, text))]
        notes = [match[0].splitlines()[-1] for match in found.values() if match]
        notes += [f"Missing: {line.removeprefix(AGAIN)}" for line, match in found.items() if not match]
        notes += [f"It shouldn't say «{line}»" for line in extra]
        status = "pass"
        if extra or not all(found.values()):
            # If the test stopped, the line may be one it never got to.
            status = "lost" if name in troubles and not extra else "fail"
        yield check | {"status": status, "note": " · ".join(notes)}


def by_hand(file):
    """The lines of the real Culla that the boxes by hand ask for, to copy them."""
    if not file.exists():
        return ""
    lines = file.read_text(errors="replace").splitlines()
    out = []
    for title, prefix, most in PARTS:
        if mine := [line for line in lines if prefix in line][-most:]:
            out.append(f"<h3>{title}</h3><pre>{html.escape(chr(10).join(mine))}</pre>")
    return "".join(out) or "<p>Its log has none of the lines the list asks for.</p>"
