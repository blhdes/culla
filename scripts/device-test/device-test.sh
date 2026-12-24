#!/bin/bash
# Culla's robot goes through the test list by itself (vault:
# Projects/Culla/Phases/fresh-install-test-pass.md), on the iPhone and never
# on the simulator.
#
# It only installs and opens «Culla pruebas» (agu.culla.pruebas): Culla with a
# pretend photo library, which can't reach the iPhone's photos. The real Culla,
# its data and Photos are never touched. This script checks that on the built
# app every time, and stops before installing anything if it isn't so.
#
# Usage (from anywhere):
#   scripts/device-test/device-test.sh             # says what it would do
#   scripts/device-test/device-test.sh build       # builds and checks it, no iPhone needed
#   scripts/device-test/device-test.sh --go        # every section, on the iPhone
#   scripts/device-test/device-test.sh --go 4 S09_Languages S07_Duplicates/test2_tooFast
#   scripts/device-test/device-test.sh report      # writes the last run's page again
#   scripts/device-test/device-test.sh shots       # says what it would take: the App Store screenshots
#   scripts/device-test/device-test.sh shots --go  # takes them in every language
#   scripts/device-test/device-test.sh shots --go es-ES ja   # only in these
#   scripts/device-test/device-test.sh collect     # after the boxes by hand from Xcode: adds
#                                                  # to that page what the real Culla wrote down
#
# Each run leaves test-results/<date-time>/REPORT.html, out of git. The screenshots
# go to store/screenshots/raw/<language>/, out of git too: the photos are his.
#
# Needs the iPhone connected and unlocked, with Developer Mode and
# Settings → Developer → Enable UI Automation on. And Do Not Disturb, so no
# call or message gets in the robot's way. UDID=… picks an iPhone; its ID is
# never written to a file of the repo (it's public).

set -euo pipefail
cd "$(dirname "$0")/../.."
here="scripts/device-test"
project="culla.xcodeproj"
scheme="Culla pruebas"
bundle="agu.culla.pruebas"
checks="CullaUITests/Checks"
derived="build/device-test"
shots="CullaUITests/StoreShots.swift"
shotsFolder="store/screenshots/raw"
shotPhotos="${PHOTOS:-$HOME/Pictures/Culla capturas/iphone}"
products="$derived/Build/Products/Sandbox-iphoneos"

stop() { echo "device-test.sh: $1" >&2; exit 1; }

# ── What to do ───────────────────────────────────────────────────────────────

mode="plan"
go=""
wanted=()
locales=()
for argument in "$@"; do
  case "$argument" in
    --go) go=1 ;;
    build|report|collect|shots) mode="$argument" ;;
    [a-z][a-z]|[a-z][a-z]-*)
      [ "$mode" = "shots" ] || stop "a language goes after «shots»"
      grep -q "func test_${argument//-/_}()" "$shots" || stop "there's no language $argument in $shots"
      locales+=("$argument") ;;
    [0-9]|[0-9][0-9])
      files=("$checks/S$(printf '%02d' "$((10#$argument))")_"*.swift)
      [ -e "${files[0]}" ] || stop "there are no checks for section $argument (6 goes with 5)"
      for file in "${files[@]}"; do wanted+=("$(basename "$file" .swift)"); done ;;
    S[0-9]*)
      file="$checks/${argument%%/*}.swift"
      [ -f "$file" ] || stop "there's no $file"
      case "$argument" in */*) grep -q "func ${argument#*/}()" "$file" || stop "there's no ${argument#*/} in $file" ;; esac
      wanted+=("$argument") ;;
    *) stop "what is «${argument}»? The usage is at the top of the script" ;;
  esac
done
if [ -n "$go" ] && [ "$mode" = "plan" ]; then mode="go"; fi
if [ ${#wanted[@]} -eq 0 ]; then
  for file in "$checks"/*.swift; do wanted+=("$(basename "$file" .swift)"); done
fi

# What a file of checks says it does, from its first lines.
about() {
  awk 'NR > 4 { if ($0 !~ /^\/\/ +[^ ]/) exit; sub(/^\/\/ +/, ""); line = line (line ? " " : "") $0 } END { print line }' "$checks/$1.swift"
}

last_run() {
  local run
  run="$(find test-results -mindepth 1 -maxdepth 1 -type d 2>/dev/null | sort | tail -1)"
  [ -n "$run" ] || stop "there are no runs yet in test-results/"
  echo "$run"
}

# ── The iPhone ───────────────────────────────────────────────────────────────

# Its ID, what it is, and what's missing to use it, one per line. Nothing if there's none.
find_iphone() {
  local list id
  list="$(mktemp)"
  xcrun devicectl list devices --json-output "$list" >/dev/null
  # The list can be old (it said there was no Developer Mode when there was):
  # asking the iPhone itself brings it up to date.
  id="$(read_iphone "$list" | head -1)"
  if [ -n "$id" ] && xcrun devicectl device info details --device "$id" >/dev/null 2>&1; then
    xcrun devicectl list devices --json-output "$list" >/dev/null
  fi
  read_iphone "$list"
  rm -f "$list"
}

read_iphone() {
  python3 - "$1" "${UDID:-}" <<'PY'
import json, sys
wanted = sys.argv[2]
for device in json.load(open(sys.argv[1]))["result"]["devices"]:
    hardware, about, link = (device.get(key, {}) for key in ("hardwareProperties", "deviceProperties", "connectionProperties"))
    # Only a real iPhone, never a simulator.
    if (hardware.get("platform"), hardware.get("deviceType"), hardware.get("reality")) != ("iOS", "iPhone", "physical"):
        continue
    if wanted and hardware.get("udid") != wanted:
        continue
    print(hardware["udid"])
    print(f"{hardware.get('marketingName')}, iOS {about.get('osVersionNumber')}")
    if link.get("tunnelState") == "unavailable":
        print("not connected: plug it in and unlock it")
    elif about.get("developerModeStatus") != "enabled":
        print("without Developer Mode: Settings → Privacy & Security → Developer Mode")
    break
PY
}

# Copies the log an app keeps while it's a test or a Debug build. It only reads.
copy_log() {
  if xcrun devicectl device copy from --device "$udid" --domain-type appDataContainer --domain-identifier "$1" \
      --source Library/Caches/device-test.log --destination "$2" >/dev/null 2>&1; then
    echo "   $(wc -l <"$2" | tr -d ' ') lines of log from $1"
  else
    echo "   no log to copy from $1"
  fi
}

udid=""
case "$mode" in plan|go|collect|shots)
  { read -r udid; read -r model; read -r missing; } < <(find_iphone 2>/dev/null) || true
  if [ -z "$udid" ]; then echo "iPhone: none paired with this Mac."
  else echo "iPhone: $model${missing:+, $missing}."
  fi
  if [ "$mode" != "plan" ] && [ "$mode$go" != "shots" ]; then
    [ -n "$udid" ] || stop "there's no iPhone to use"
    [ -z "$missing" ] || stop "the iPhone is $missing"
  fi ;;
esac

# ── Building it, and checking that it's safe ─────────────────────────────────

build() {
  echo "== the texts and names the robot looks for"
  python3 "$here/check.py" . || stop "the robot looks for things that aren't there"
  echo "== building «Culla pruebas»"
  xcodebuild build-for-testing -project "$project" -scheme "$scheme" -configuration Sandbox \
    -derivedDataPath "$derived" -quiet "$@"
  echo "== can it reach the photos?"
  inspect
}

inspect() {
  local app="$products/culla.app" robot="$products/CullaUITests-Runner.app/PlugIns/CullaUITests.xctest"
  local id key binary name calls loads count=0
  id="$(/usr/libexec/PlistBuddy -c 'Print :CFBundleIdentifier' "$app/Info.plist")"
  [ "$id" = "$bundle" ] || stop "NOT installing: the app is $id, not $bundle"
  # Without these texts iOS doesn't even let an app ask for the photos.
  for key in NSPhotoLibraryUsageDescription NSPhotoLibraryAddUsageDescription; do
    if /usr/libexec/PlistBuddy -c "Print :$key" "$app/Info.plist" >/dev/null 2>&1; then
      stop "NOT installing: the app could ask for access to the photos"
    fi
  done
  while IFS= read -r binary; do
    case "$(file -b "$binary")" in *Mach-O*) ;; *) continue ;; esac
    name="$(basename "$binary")"
    calls="$(nm -u "$binary" 2>/dev/null)" || stop "NOT installing: $name can't be read"
    loads="$(otool -L "$binary")" || stop "NOT installing: $name can't be read"
    if grep -qE '_(OBJC_CLASS_\$_)?PH[A-Z]|_\$sSo[0-9]+PH' <<<"$calls"; then stop "NOT installing: $name calls Photos"; fi
    if grep -qE '/Photos(UI)?\.framework/' <<<"$loads"; then stop "NOT installing: $name loads Photos"; fi
    count=$((count + 1))
  done < <(find "$app" "$robot" -type f)
  [ "$count" -ge 2 ] || stop "NOT installing: the app or the robot isn't where it should be"
  echo "   no: $id doesn't call Photos anywhere, and neither does the robot"
}

# ── The robot ────────────────────────────────────────────────────────────────

# Leaves in a folder what the tests in `wanted` did.
run_robot() {
  local run="$1" only=() check
  for check in "${wanted[@]}"; do only+=("-only-testing:CullaUITests/$check"); done
  printf '%s\n' "${wanted[@]}" >"$run/wanted.txt"
  echo "== on the iPhone: ${wanted[*]}"
  echo "   Leave it unlocked and don't touch it. The first time, iOS asks for its code."
  # It says no when a check fails, and that's for the report.
  xcodebuild test-without-building -project "$project" -scheme "$scheme" -configuration Sandbox \
    -destination "platform=iOS,id=$udid" -derivedDataPath "$derived" "${only[@]}" -resultBundlePath "$run/run.xcresult" \
    -test-timeouts-enabled YES -default-test-execution-time-allowance 900 -maximum-test-execution-time-allowance 900 \
    2>&1 | tee "$run/xcodebuild.log" | grep -E "error:|Test Case .*(passed|failed)|\*\* TEST" || true
  [ -d "$run/run.xcresult" ] || stop "Xcode left no results: $run/xcodebuild.log says why"
  if grep -q "Timed out while enabling automation mode" "$run/xcodebuild.log"; then
    stop "the robot didn't start: the iPhone was locked, or asked for its code and nobody typed it within a minute"
  fi
  xcrun xcresulttool get test-results tests --path "$run/run.xcresult" >"$run/tests.json"
  xcrun xcresulttool export attachments --path "$run/run.xcresult" --output-path "$run/attachments" >/dev/null
  copy_log "$bundle" "$run/sandbox.log"
}

# The photos of the screenshots, from this Mac to the test app's own folder.
copy_photos() {
  local there
  echo "== copying the photos to «${scheme}»"
  xcrun devicectl device install app --device "$udid" "$products/culla.app" >/dev/null
  xcrun devicectl device copy to --device "$udid" --domain-type appDataContainer --domain-identifier "$bundle" \
    --source "$shotPhotos" --destination Documents/StorePhotos >/dev/null
  there="$(xcrun devicectl device info files --device "$udid" --domain-type appDataContainer --domain-identifier "$bundle" \
    --subdirectory Documents/StorePhotos 2>/dev/null | grep -c '\.jpg' || true)"
  [ "$there" -ge "$(find "$shotPhotos" -name '*.jpg' | wc -l)" ] || stop "only $there photos got to the iPhone"
  echo "   $there photos"
}

# Puts each picture in its language's folder. A language that didn't get to the
# end keeps the ones it had.
save_shots() {
  python3 - "$1" "$shotsFolder" <<'PY'
import json, re, shutil, sys
from pathlib import Path
run, folder = Path(sys.argv[1]), Path(sys.argv[2])

def tests(nodes):
    for node in nodes:
        if node.get("nodeType") == "Test Case":
            yield node["name"].removeprefix("test_").removesuffix("()").replace("_", "-"), node.get("result")
        yield from tests(node.get("children", []))

results = dict(tests(json.loads((run / "tests.json").read_text())["testNodes"]))
found = {}
for test in json.loads((run / "attachments/manifest.json").read_text()):
    for picture in test["attachments"]:
        match = re.match(r"shot__([\w-]+?)__([a-z0-9-]+)", picture.get("suggestedHumanReadableName", ""))
        if match:
            found.setdefault(match[1], {})[match[2]] = run / "attachments" / picture["exportedFileName"]
wrong = 0
for locale, result in results.items():
    if result != "Passed":
        wrong += 1
        print(f"   ❌ {locale}: it stopped after {len(found.get(locale, {}))}. The ones from before are still there")
        continue
    target = folder / locale
    shutil.rmtree(target, ignore_errors=True)
    target.mkdir(parents=True)
    for name, file in found[locale].items():
        shutil.copy(file, target / f"{name}.png")
    print(f"   ✅ {locale}: {len(found[locale])}")
sys.exit(1 if wrong or not results else 0)
PY
}

write_report() {
  echo "== the report"
  python3 -B "$here/report.py" "$1"
  echo "   $1/REPORT.html (test-results/ takes $(du -sh test-results | cut -f1 | tr -d ' '): the recordings are in there)"
  if [ -t 1 ]; then open "$1/REPORT.html"; fi
}

# ── Doing it ─────────────────────────────────────────────────────────────────

case "$mode" in
  plan)
    for check in "${wanted[@]}"; do echo "· $check: $(about "${check%%/*}")"; done
    echo "Only «Culla pruebas» is installed and opened, with its pretend photos."
    echo "This was just the plan: --go does it."
    ;;

  shots)
    wanted=()
    if [ ${#locales[@]} -eq 0 ]; then
      while IFS= read -r name; do locales+=("$name"); done < <(sed -nE 's/.*func test_([A-Za-z_]+)\(\).*/\1/p' "$shots" | tr _ -)
    fi
    for locale in "${locales[@]}"; do wanted+=("StoreShots/test_${locale//-/_}"); done
    echo "· the App Store screenshots in ${locales[*]} → $shotsFolder/"
    [ -d "$shotPhotos" ] || stop "there are no photos in $shotPhotos: store/screenshots/photos.py makes them"
    if [ -z "$go" ]; then
      echo "This was just the plan: --go takes them."
      exit 0
    fi
    git check-ignore -q "$shotsFolder/x" || stop "$shotsFolder/ has to be in .gitignore first: the photos are his, and the repo is public"
    run="build/shots"
    if pgrep -f "xcodebuild (test|test-without-building) " >/dev/null; then stop "another robot is using an iPhone from this Mac: wait for it"; fi
    rm -rf "$run"
    mkdir -p "$run"
    build -destination "platform=iOS,id=$udid" -allowProvisioningUpdates
    copy_photos
    run_robot "$run"
    echo "== the screenshots"
    save_shots "$run" || stop "not all of them. What the robot did is in $run/run.xcresult"
    # The recordings are only for finding out what went wrong.
    rm -rf "$run"
    echo "   $((SECONDS / 60)) minutes in all"
    ;;

  build) build -destination "generic/platform=iOS" CODE_SIGNING_ALLOWED=NO ;;

  report)
    run="$(last_run)"
    write_report "$run"
    ;;

  collect)
    run="$(last_run)"
    copy_log agu.culla "$run/culla.log"
    write_report "$run"
    ;;

  go)
    run="test-results/$(date +%Y-%m-%d-%H%M)"
    mkdir -p "$run"
    build -destination "platform=iOS,id=$udid" -allowProvisioningUpdates
    run_robot "$run"
    write_report "$run"
    echo "   $((SECONDS / 60)) minutes in all"
    ;;
esac
