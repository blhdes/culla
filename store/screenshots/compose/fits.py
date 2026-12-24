"""Reads HyperFrames' check: does every caption fit, and can it be read?

python3 -I fits.py <check.json> <how many pictures>
"""
import json
import sys

with open(sys.argv[1], encoding="utf-8") as file:
    check = json.load(file)

problems = []
for part in ("lint", "runtime", "layout", "contrast"):
    for finding in check[part]["findings"]:
        if finding["severity"] == "error":
            problems.append(f"{part}: {finding['message'][:160]} ({finding.get('selector', '')[:60]})")
looked = len(check["layout"]["samples"])
if looked < int(sys.argv[2]):
    problems.append(f"only {looked} of {sys.argv[2]} pictures were looked at")

for problem in problems:
    print("   ❌", problem)
if problems:
    sys.exit(1)
print(f"   yes: {looked} looked at, contrast too")
