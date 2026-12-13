#!/bin/bash
# Culla device test: the automatable part of the fresh-install test pass
# (vault: Projects/Culla/Phases/fresh-install-test-pass.md), on the iPhone
# (never the simulator), plus the log lines section 10 asks for.
#
# Usage (from anywhere):
#   scripts/device-test/device-test.sh                 # dry run: shows the plan
#   scripts/device-test/device-test.sh --go            # every automated block
#   scripts/device-test/device-test.sh --go --fresh    # first deletes Culla from the
#                                                      # iPhone (its data too) for section 1
#   scripts/device-test/device-test.sh --go 3 10       # only sections 3 and 10
#   scripts/device-test/device-test.sh --go 11         # photo access denied, then full again
#   scripts/device-test/device-test.sh collect         # after the boxes by hand:
#                                                      # copy the log, rewrite the report
#
# Each run writes test-results/<date-time>/REPORT.md. test-results/ stays
# out of git: the screens show your photos.
#
# Needs: the CullaUITests target (see the checklist, "Automation"), the
# iPhone connected and unlocked, Developer Mode on, and
# Settings → Developer → Enable UI Automation on. Face ID once per run.
# UDID=… picks a device; its ID is never written to a file (public repo).

set -euo pipefail
cd "$(dirname "$0")/../.."
repo="$(pwd)"
here="scripts/device-test"

project="culla.xcodeproj"
scheme="${SCHEME:-culla}"
target="CullaUITests"
bundle="agu.culla"
derived="build/device-test"

tests_for() {
  case "$1" in
    1) echo "test01_firstLaunch test02_tour" ;;
    3) echo "test03_homeCalendar" ;;
    4) echo "test04_settings" ;;
    8) echo "test08_insights" ;;
    9) echo "test09_languages" ;;
    10) echo "test10_freedSpace test10_clutterChip test10_clutterDeck" ;;
    11) echo "test11_photoAccess" ;;
    *) echo "" ;;
  esac
}
about() {
  case "$1" in
    1) echo "first launch after --fresh (photo prompt, splash, tour timing), the tour's 3 stops, Saltar, light/dark contrast" ;;
    3) echo "calendar starts on Monday, fast scroll, reopen speed, Este día shows today" ;;
    4) echo "Respuesta háptica ON, Panel de galerías line swaps (put back after)" ;;
    8) echo "Insights: chart frame, Almacenamiento opens" ;;
    9) echo "English and German: Home, Settings, panel lines, clipped-text audit" ;;
    10) echo "freed-space line on your current trash, clutter chips (15 skips), clutter deck as free and Pro, Home wall" ;;
    11) echo "resets photo access: denied screen + Abrir Ajustes, then full access again (only when asked)" ;;
  esac
}

mode="plan"
fresh=false
blocks=()
for argument in "$@"; do
  case "$argument" in
    --go) mode="go" ;;
    --fresh) fresh=true ;;
    collect) mode="collect" ;;
    [0-9]|1[0-1]) blocks+=("$argument") ;;
    *) echo "device-test.sh: unknown argument $argument" >&2; exit 1 ;;
  esac
done
[ ${#blocks[@]} -eq 0 ] && blocks=(1 3 4 8 9 10)

find_iphone() {
  local list
  list="$(mktemp)"
  xcrun devicectl list devices --json-output "$list" >/dev/null
  python3 -I - "$list" <<'PY'
import json, sys
devices = json.load(open(sys.argv[1]))["result"]["devices"]
# Only a real iPhone, never a simulator.
phones = [d for d in devices
          if d.get("hardwareProperties", {}).get("platform") == "iOS"
          and d.get("hardwareProperties", {}).get("deviceType") == "iPhone"
          and d.get("hardwareProperties", {}).get("reality") == "physical"]
if not phones:
    sys.exit("device-test.sh: no physical iPhone paired with this Mac")
print(phones[0]["hardwareProperties"]["udid"])
PY
  rm -f "$list"
}

copy_log() {
  # The app writes it in Debug builds (culla/Helpers/DeviceTestLog.swift).
  if xcrun devicectl device copy from --device "$udid" \
      --domain-type appDataContainer --domain-identifier "$bundle" \
      --source Library/Caches/device-test.log --destination "$1/device-test.log" >/dev/null 2>&1; then
    echo "   log: $(wc -l <"$1/device-test.log" | tr -d ' ') lines copied from the iPhone"
  else
    echo "   log: nothing to copy (is a Debug build installed, and was it opened?)"
  fi
}

udid="${UDID:-$(find_iphone 2>/dev/null || true)}"
if [ -n "$udid" ]; then
  echo "iPhone: found (ID kept out of files)."
elif [ "$mode" = "plan" ]; then
  echo "iPhone: not connected right now (needed for --go and collect)."
else
  echo "device-test.sh: no physical iPhone paired with this Mac" >&2
  exit 1
fi

if [ "$mode" = "plan" ]; then
  [ -d "$target" ] || echo "⚠️  No $target folder yet: create the target first (checklist, Automation)."
  $fresh && echo "· --fresh: deletes Culla from the iPhone first. Its own data goes (galleries list, stats, trash list, settings); your photos and albums in Photos stay."
  for block in "${blocks[@]}"; do
    [ -n "$(tests_for "$block")" ] && echo "· section $block: $(about "$block")"
  done
  echo "Never deletes, sorts or favourites a photo, never creates a gallery. Skips count in Insights."
  echo "Dry run. --go installs a Debug Culla and the test runner on the iPhone and runs them."
  exit 0
fi

if [ "$mode" = "collect" ]; then
  run="$(ls -d test-results/*/ 2>/dev/null | sort | tail -1)"
  run="${run%/}"
  if [ -z "$run" ]; then
    run="test-results/$(date +%Y-%m-%d-%H%M)"
    mkdir -p "$run"
  fi
  echo "== collect into $run"
  copy_log "$run"
  python3 -I "$here/report.py" "$run" "$repo"
  exit 0
fi

[ -d "$target" ] || { echo "device-test.sh: no $target target yet (checklist, Automation)" >&2; exit 1; }

run="test-results/$(date +%Y-%m-%d-%H%M)"
mkdir -p "$run"
only=()
for block in "${blocks[@]}"; do
  for method in $(tests_for "$block"); do
    only+=("-only-testing:$target/DeviceChecks/$method")
  done
done

if $fresh; then
  echo "== delete Culla from the iPhone (fresh install)"
  xcrun devicectl device uninstall app --device "$udid" "$bundle" >/dev/null
fi

echo "== build (Debug, for the iPhone)"
xcodebuild build-for-testing \
  -project "$project" -scheme "$scheme" -configuration Debug \
  -destination "platform=iOS,id=$udid" -derivedDataPath "$derived" \
  -allowProvisioningUpdates -quiet

echo "== run sections ${blocks[*]} on the iPhone (unlock it, Face ID when asked)"
set +e
xcodebuild test-without-building \
  -project "$project" -scheme "$scheme" -configuration Debug \
  -destination "platform=iOS,id=$udid" -derivedDataPath "$derived" \
  "${only[@]}" -resultBundlePath "$run/run.xcresult" \
  | grep -E "error:|Test Case .*(passed|failed)|\*\* TEST"
set -e

echo "== collect"
xcrun xcresulttool export attachments --path "$run/run.xcresult" --output-path "$run/attachments" >/dev/null
copy_log "$run"
python3 -I "$here/report.py" "$run" "$repo"
echo "Open $run/REPORT.md. Then the ✋ boxes by hand, from Xcode (Debug), and: $here/device-test.sh collect"
