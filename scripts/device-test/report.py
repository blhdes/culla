#!/usr/bin/env python3
"""Builds REPORT.md for one device-test run.

Reads what device-test.sh gathered in the run folder:
  attachments/       xcresulttool's export (manifest.json + files), if UI tests ran
  device-test.log    the app's own log, copied from the iPhone
and writes REPORT.md beside them: the automated checks, the screens to look
at, the log lines the fresh-install test pass asks for (section 10), a
translation check of the string catalog, and the boxes left by hand.

Usage: report.py <run folder> <repo root>
"""

import json
import re
import shutil
import sys
from pathlib import Path

# ── What this app's checklist asks for ─────────────────────────────────────

APP = "Culla"
# The checklist lives in the Obsidian vault, not the (public) repo.
CHECKLIST = Path.home() / "Claude/Obsidian/Projects/Culla/Phases/fresh-install-test-pass.md"
CATALOG = "culla/Localizable.xcstrings"

# Strings sections 4 and 9 care about.
CATALOG_KEYS = [
    "Galleries panel",
    "Right",
    "Left",
    "Swipe right to sort, left to dismiss",
    "Swipe left to sort, right to dismiss",
    "Already in %@",
    "Untitled",
    "Deleting frees %@",
    "Flag clutter",
    "Looking for clutter…",
    "No clutter left",
    "Screenshot",
    "Document",
    "Low quality",
    "Dirty lens",
]
CATALOG_LANGUAGES = ["es", "de", "fr", "it", "ja", "pt-BR", "zh-Hans"]

# One block per spike or part: (title, prefix, lines worth copying, how many).
LOG_PARTS = [
    ("Part F · freed space", "[storage]", [r"measured"], 6),
    ("Part V · duplicates", "[dupes]", [r"scanned", r"DISAGREE", r"spike:"], 12),
    ("Part Q0/Q/Q5 · clutter", "[quality]", [r"spike summary", r"loaded \d+ cached", r"clutter deck"], 14),
    ("Part C · cleanup", "[cleanup]", [r"full scan", r"no deletions", r"photos gone", r"library change"], 12),
    ("Part B · album import", "[import]", [r"photos/s", r"background task", r"stopped at"], 10),
    ("Part G · gallery suggestion", "[suggest]", [r"photos in \d+ galleries", r"looks of", r"backtest"], 24),
    ("Part H0 · video highlights", "[video]", [r"spike summary", r"#\d+"], 14),
    ("Part S0 · shared album", "[shared]", [r"."], 14),
    ("Part R0 · star ratings", "[rating]", [r"set 3", r"predicate", r"crash"], 10),
]


def log_sections(lines):
    """Each part's lines, as section 10 of the checklist asks for them."""
    out = []
    for title, prefix, wanted, limit in LOG_PARTS:
        mine = [l for l in lines if prefix in l]
        out.append(f"\n### {title} (`{prefix}`)\n")
        if not mine:
            out.append("_None yet._\n")
            continue
        # Spike summaries are blocks: keep the lines that follow their header.
        picked, in_summary = [], 0
        for line in mine:
            if "spike summary" in line or "── " in line:
                in_summary = 10 if prefix == "[suggest]" else 6   # its block is longer
            if in_summary or any(re.search(p, line) for p in wanted):
                picked.append(line)
                in_summary = max(in_summary - 1, 0)
        picked = picked[-limit:] if picked else mine[-limit:]
        if prefix == "[dupes]":
            pairs = re.findall(r"old=([\d.]+) new=([\d.]+)", "\n".join(mine))
            differ = sum(1 for old, new in pairs if old != new)
            out.append(f"{'✅' if pairs and not differ else '❌'} {len(pairs)} old/new lines, {differ} differ.\n")
        out.append(f"{len(mine)} lines; the ones the checklist asks for:\n")
        out.append("```\n" + "\n".join(picked) + "\n```\n")
    return out


# ── The engine (the same in every app) ─────────────────────────────────────

ICON = {"pass": "✅", "fail": "❌", "review": "👀", "skip": "⏭️"}
SHOT = re.compile(r"^(?P<id>[A-Z]\d+(?:\.[A-Za-z0-9]+)*)__(?P<name>[A-Za-z0-9-]+)")
CHECKS = re.compile(r"^checks__(?P<block>[A-Z0-9]+)")


def read_attachments(run):
    """Checks and screenshots from the exported xcresult attachments."""
    folder = run / "attachments"
    checks, shots = [], []
    manifest = folder / "manifest.json"
    if not manifest.exists():
        return checks, shots
    (run / "shots").mkdir(exist_ok=True)
    for test in json.loads(manifest.read_text()):
        for item in test.get("attachments", []):
            name = item.get("suggestedHumanReadableName", "")
            source = folder / item["exportedFileName"]
            if m := CHECKS.match(name):
                checks += json.loads(source.read_text())
            elif m := SHOT.match(name):
                target = run / "shots" / f"{m['id']}__{m['name']}.png"
                shutil.copy(source, target)
                shots.append((m["id"], m["name"], target.name))
    return checks, shots


def manual_items(checklist):
    """Boxes tagged ✋ in the checklist, under their headings."""
    groups, heading = {}, ""
    if not checklist.exists():
        return {"(checklist not found)": [str(checklist)]}
    for line in checklist.read_text().splitlines():
        if line.startswith("## "):
            heading = line[3:].strip()
        elif re.match(r"^\s*- \[ \] ✋", line):
            groups.setdefault(heading, []).append(line.strip()[6:].replace("✋", "", 1).strip())
    return groups


def catalog_table(path):
    if not path.exists():
        return []
    strings = json.loads(path.read_text())["strings"]
    out = ["| Key | " + " | ".join(CATALOG_LANGUAGES) + " |", "|---|" + "---|" * len(CATALOG_LANGUAGES)]
    missing = 0
    for key in CATALOG_KEYS:
        localizations = strings.get(key, {}).get("localizations", {})
        cells = []
        for language in CATALOG_LANGUAGES:
            unit = localizations.get(language, {}).get("stringUnit", {})
            if unit.get("state") == "translated":
                cells.append("✅")
            else:
                cells.append("❌")
                missing += 1
        out.append(f"| `{key}` | " + " | ".join(cells) + " |")
    out.insert(0, "All translated.\n" if missing == 0 else f"❌ {missing} missing translations.\n")
    return out


def main():
    run, repo = Path(sys.argv[1]), Path(sys.argv[2])
    checks, shots = read_attachments(run)
    log_file = run / "device-test.log"
    lines = log_file.read_text(errors="replace").splitlines() if log_file.exists() else []
    manual = manual_items(Path(CHECKLIST) if Path(CHECKLIST).is_absolute() else repo / CHECKLIST)

    counts = {k: sum(1 for c in checks if c["status"] == k) for k in ICON}
    left = sum(len(v) for v in manual.values())

    out = [f"# {APP} · device test · {run.name}\n"]
    out.append(f"✅ {counts['pass']} · ❌ {counts['fail']} · 👀 {counts['review']} to look at · ✋ {left} left by hand"
               + ("" if checks else " · _no UI tests in this run_") + "\n")

    if checks:
        out.append("## Automated checks\n")
        out.append("| ID | Check | | Note |")
        out.append("|---|---|---|---|")
        for c in sorted(checks, key=lambda c: (c["id"].split(".")[0], c["status"] != "fail")):
            note = c["note"].replace("|", "/").replace("\n", " ")
            out.append(f"| {c['id']} | {c['title']} | {ICON.get(c['status'], c['status'])} | {note} |")
        out.append("")

    if shots:
        out.append("## Screens\n")
        current = None
        for check_id, name, file in shots:
            if check_id != current:
                out.append(f"\n**{check_id}**\n")
                current = check_id
            out.append(f'<img src="shots/{file}" width="180" title="{name}">')
        out.append("")

    out.append("\n## From the log (Results, ready to paste)\n")
    out.append(f"_{len(lines)} lines in `device-test.log`._\n" if lines else "_No log copied from the iPhone._\n")
    out += log_sections(lines)

    out.append("\n## Translations (string catalog)\n")
    out += catalog_table(repo / CATALOG)

    if manual:
        out.append("\n## Left for you (✋)\n")
        for heading, items in manual.items():
            out.append(f"\n**{heading}**\n")
            out += [f"- [ ] {item}" for item in items]

    (run / "REPORT.md").write_text("\n".join(out) + "\n")
    print(f"   report: {run / 'REPORT.md'}")
    if counts["fail"]:
        print(f"   ❌ {counts['fail']} checks failed")


if __name__ == "__main__":
    main()
