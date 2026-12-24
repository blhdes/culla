#!/usr/bin/env python3
"""Turns one run of the robot into one page: REPORT.html.

Reads what device-test.sh left in the run's folder:
  wanted.txt     the checks it was for
  tests.json     how each one ended, from Xcode
  attachments/   what the robot wrote down, its pictures and the recordings
  sandbox.log    what the test app wrote down meanwhile
  culla.log      the same from the real Culla in Debug, after the boxes by hand
and the test list in the vault, for the text of each box. Beside the page it
leaves results.json, with the same results for Claude.

Usage: report.py <run folder>
"""

import html
import json
import re
import sys
from datetime import datetime
from pathlib import Path

from logs import by_hand, from_the_robot
from results import not_reached, read_attachments, read_checklist, read_troubles

# The list lives in the Obsidian vault, not in the (public) repo.
CHECKLIST = Path.home() / "Claude/Obsidian/Projects/Culla/Phases/fresh-install-test-pass.md"

# From fine to wrong. A box is as bad as the worst of its checks.
STATUS = {"skip": "⏭️", "pass": "✅", "review": "👀", "lost": "⚠️", "fail": "❌"}
RANK = list(STATUS)

STYLE = """
:root { color-scheme: light dark; font: 16px/1.5 -apple-system, sans-serif }
body { max-width: 1000px; margin: 40px auto 120px; padding: 0 20px }
h1 { font-size: 30px; margin: 0 0 4px } h2 { font-size: 22px; margin: 64px 0 8px }
h3 { font-size: 16px; margin: 32px 0 2px } p { margin: 0 0 8px; opacity: .7 }
ul { margin: 6px 0; padding-left: 0; list-style: none } small { opacity: .65 }
.frames { display: flex; gap: 14px; overflow-x: auto; padding: 8px 0 } figure { margin: 0; flex: none }
img, video { height: 420px; border-radius: 14px; display: block } figcaption { font-size: 13px; opacity: .65 }
.strip img { height: 260px } pre { font-size: 13px; overflow-x: auto; opacity: .85 } summary { cursor: pointer }
"""


def plain(text):
    """The list's Markdown, as plain text."""
    return html.escape(re.sub(r"\[\[[^|\]]*\|?([^\]]*)\]\]|\*\*|`", lambda m: m[1] or "", text))


def frames(pictures):
    out = []
    for name, file in pictures:
        kind = "strip" if "strip" in file else "one"
        media = f'<video src="pictures/{file}" controls muted></video>' if file.endswith(".mp4") else f'<a href="pictures/{file}"><img src="pictures/{file}" loading="lazy"></a>'
        out.append(f'<figure class="{kind}">{media}<figcaption>{html.escape(name)}</figcaption></figure>')
    return f'<div class="frames">{"".join(out)}</div>' if out else ""


def box_part(box, checks, pictures, boxes):
    _, text, _ = boxes.get(box, ("", "", ""))
    lines = []
    for check in sorted(checks, key=lambda c: -RANK.index(c["status"])):
        note = f" <small>{html.escape(check['note'])}</small>" if check["note"] else ""
        lines.append(f"<li>{STATUS[check['status']]} {html.escape(check['title'])}.{note}</li>")
    return f"<h3>{box}</h3><p>{plain(text)}</p><ul>{''.join(lines)}</ul>{frames(pictures)}"


def page(name, checks, worst, pictures, boxes, log):
    order = {box: place for place, box in enumerate(boxes)}
    answered = sorted(checks, key=lambda box: order.get(box, 999))
    having = {status: [box for box in answered if worst[box] == status] for status in STATUS}
    left = {box: value for box, value in boxes.items() if "✋" in value[0]}

    counts = {status: len(found) for status, found in having.items()}
    summary = f"✅ {counts['pass']} · ❌ {counts['fail']} · ⚠️ {counts['lost']} the robot didn't get to · 👀 {counts['review']} to look at · ✋ {len(left)} by hand"
    if counts["skip"]:
        summary += f" · ⏭️ {counts['skip']} not for this iPhone"
    out = [f"<h1>Culla, by the robot</h1><p>{name}</p><p>{summary}</p>"]
    for status, title, text in [
        ("fail", "Wrong", ""),
        ("lost", "It didn't get there", "The robot stopped before these. The last picture is what it had in front."),
        ("review", "To look at", "No machine can tell if these are right. A strip is four moments of one gesture, from the recording."),
    ]:
        if having[status]:
            out.append(f"<h2>{title}</h2>" + (f"<p>{text}</p>" if text else ""))
            out += [box_part(box, checks[box], pictures.get(box, []), boxes) for box in having[status]]
    if fine := having["pass"] + having["skip"]:
        out.append(f"<h2>Fine</h2><details><summary>{len(fine)} boxes</summary>")
        out += [box_part(box, checks[box], pictures.get(box, []), boxes) for box in fine]
        out.append("</details>")
    if left:
        out.append("<h2>By hand</h2>")
        heading = None
        for box, (mark, text, title) in left.items():
            if title != heading:
                out.append(f"<h3>{plain(title)}</h3>")
                heading = title
            out.append(f"<p>{mark} {box} {plain(text)}</p>")
    if log:
        out.append("<h2>What the real Culla wrote down (Debug)</h2>" + log)
    return f'<!doctype html><meta charset="utf-8"><title>Culla {name}</title><style>{STYLE}</style>' + "\n".join(out), summary


def main():
    run = Path(sys.argv[1])
    try:
        since = datetime.strptime(run.name, "%Y-%m-%d-%H%M").astimezone()
    except ValueError:
        since = None   # Not one of the script's folders: the whole log.

    written, pictures = read_attachments(run)
    troubles = read_troubles(run)
    checks = {}
    for check in [*sum(written.values(), []), *not_reached(run, written, troubles), *from_the_robot(run / "sandbox.log", since, written, troubles)]:
        checks.setdefault(check["id"], []).append(check)
    worst = {box: max((check["status"] for check in found), key=RANK.index) for box, found in checks.items()}

    text, summary = page(run.name, checks, worst, pictures, read_checklist(CHECKLIST), by_hand(run / "culla.log"))
    (run / "REPORT.html").write_text(text)
    (run / "results.json").write_text(json.dumps(
        [{"box": box, "status": worst[box], "checks": found} for box, found in checks.items()], ensure_ascii=False, indent=1))
    print(f"   {summary}")
    for box, status in worst.items():
        if status in ("fail", "lost"):
            print(f"   {STATUS[status]} {box}: {next(check['title'] for check in checks[box] if check['status'] == status)}")


if __name__ == "__main__":
    main()
