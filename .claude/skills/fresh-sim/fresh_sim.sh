#!/bin/zsh
# Build the latest origin/main and launch it on a freshly erased simulator,
# so the jar starts brand new (no save, first ladybug, starting garden).
#
# Usage: fresh_sim.sh [device type name]   (default: "iPhone 17")
#
# Builds in its own worktree (../ladybug-lodge-sim, detached at origin/main),
# never touching the main folder's branch. The simulator is a dedicated one
# ("Critters Fresh") that is erased every run; your other simulators are left alone.
set -euo pipefail

REPO="$(git -C "$(dirname "$0")" rev-parse --path-format=absolute --git-common-dir)/.."
REPO="$(cd "$REPO" && pwd)"
SIM_TREE="$(dirname "$REPO")/ladybug-lodge-sim"
DEVICE_NAME="Critters Fresh"
DEVICE_TYPE_NAME="${1:-iPhone 17}"
BUNDLE_ID="com.byrnegr.littleCrittersV2"

step() { print -P "%F{green}==>%f $*"; }

step "Fetching origin/main"
git -C "$REPO" fetch -q origin main

if [[ ! -d "$SIM_TREE" ]]; then
  step "Creating build worktree at $SIM_TREE"
  git -C "$REPO" worktree add -q --detach "$SIM_TREE" origin/main
else
  step "Moving build worktree to origin/main"
  git -C "$SIM_TREE" checkout -q --detach --force origin/main
  git -C "$SIM_TREE" clean -fdq -e build -e .dart_tool -e ios/Pods
fi
print "    $(git -C "$SIM_TREE" log --oneline -1)"

step "Building (debug, simulator)"
cd "$SIM_TREE"
flutter pub get >/dev/null
flutter build ios --simulator --debug
APP="$SIM_TREE/build/ios/iphonesimulator/Runner.app"

# Find (or create) the dedicated simulator.
UDID="$(xcrun simctl list devices -j | python3 -c '
import json, sys
name = sys.argv[1]
for runtime, devs in json.load(sys.stdin)["devices"].items():
    for d in devs:
        if d["name"] == name and d.get("isAvailable", True):
            print(d["udid"]); sys.exit()
' "$DEVICE_NAME")"

TYPE_ID="$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
name = sys.argv[1]
for t in json.load(sys.stdin)["devicetypes"]:
    if t["name"] == name: print(t["identifier"]); break
' "$DEVICE_TYPE_NAME")"
[[ -n "$TYPE_ID" ]] || { print "No simulator device type named '$DEVICE_TYPE_NAME'"; exit 1; }

if [[ -n "$UDID" ]]; then
  CURRENT_TYPE="$(xcrun simctl list devices -j | python3 -c '
import json, sys
for devs in json.load(sys.stdin)["devices"].values():
    for d in devs:
        if d["udid"] == sys.argv[1]: print(d.get("deviceTypeIdentifier", ""))
' "$UDID")"
  if [[ "$CURRENT_TYPE" != "$TYPE_ID" ]]; then
    step "Replacing $DEVICE_NAME with a $DEVICE_TYPE_NAME"
    xcrun simctl shutdown "$UDID" 2>/dev/null || true
    xcrun simctl delete "$UDID"
    UDID=""
  fi
fi

if [[ -z "$UDID" ]]; then
  RUNTIME="$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
rs = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
print(sorted(rs, key=lambda r: [int(x) for x in r["version"].split(".")])[-1]["identifier"])
')"
  step "Creating simulator $DEVICE_NAME ($DEVICE_TYPE_NAME)"
  UDID="$(xcrun simctl create "$DEVICE_NAME" "$TYPE_ID" "$RUNTIME")"
fi

step "Erasing $DEVICE_NAME ($UDID)"
xcrun simctl shutdown "$UDID" 2>/dev/null || true
xcrun simctl erase "$UDID"

step "Booting, installing and launching"
xcrun simctl boot "$UDID"
# The Simulator app may not be installed (the desktop app's panel shows it instead).
open -b com.apple.iphonesimulator --args -CurrentDeviceUDID "$UDID" 2>/dev/null || true
xcrun simctl bootstatus "$UDID" >/dev/null
xcrun simctl install "$UDID" "$APP"
xcrun simctl launch "$UDID" "$BUNDLE_ID" >/dev/null

step "Done: $(git -C "$SIM_TREE" log --oneline -1) on $DEVICE_NAME ($UDID), fresh save"
print "UDID=$UDID"
