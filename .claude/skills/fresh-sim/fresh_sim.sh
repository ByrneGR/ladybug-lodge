#!/bin/zsh
# Builds the latest origin/main and starts it on a just-erased simulator, so
# the jar opens as a brand-new player sees it (no save, first ladybug, the
# starting garden).
#
#   fresh_sim.sh                      update, build, wipe, install, launch
#   fresh_sim.sh --no-pull            skip the update (build what the build
#                                     worktree has now)
#   fresh_sim.sh "iPhone 17 Pro Max"  another device type (default iPhone 17)
#
# Builds in its own worktree (../ladybug-lodge-sim, detached at origin/main),
# never touching the main folder's branch or any chat's worktree. The
# simulator is a dedicated one ("Critters Fresh") that is erased every run;
# other simulators, and the saves on them, are left alone.
#
# Progress: in a terminal it draws a bar. Otherwise it prints one line per
# step and per 10% (`[3/6] 42% Building the app`), ending in `[done] 100%`
# or `[failed] <step>`. Percentages are estimated from how long each step
# took last time (kept in the build worktree's build/fresh-sim-times).
set -euo pipefail
zmodload zsh/datetime zsh/mathfunc

pull=1 device_type="iPhone 17"
for arg in "$@"; do
  case $arg in
    --no-pull) pull=0 ;;
    -*) echo "Usage: fresh_sim.sh [--no-pull] [device type]" >&2; exit 2 ;;
    *) device_type=$arg ;;
  esac
done

bundle=com.byrnegr.littleCrittersV2
simulator="Critters Fresh"
repo=${$(git -C "${0:A:h}" rev-parse --path-format=absolute --git-common-dir):h}
tree=${repo:h}/ladybug-lodge-sim

# --- The build worktree ---------------------------------------------------------
# Set up before the progress starts, since the log lives in it.

if [[ -e $tree ]]; then
  if [[ -n $(git -C "$tree" branch --show-current 2>/dev/null) ]]; then
    echo "$tree is on branch '$(git -C "$tree" branch --show-current)', so a chat may be using it. Not moving it." >&2
    print "[failed] Updating main"; exit 1
  fi
elif (( pull )); then
  git -C "$repo" fetch --quiet origin main
  git -C "$repo" worktree add --quiet --detach "$tree" origin/main
else
  echo "No build worktree at $tree yet; run without --no-pull first." >&2
  print "[failed] Updating main"; exit 1
fi

cd "$tree"
mkdir -p build
log=$tree/build/fresh-sim.log
times_file=$tree/build/fresh-sim-times
: >"$log"

# --- Progress -------------------------------------------------------------------

names=("Updating main" "Getting packages" "Building the app"
  "Wiping the simulator" "Booting the simulator" "Installing and launching")
# Seconds each step takes, from the last run (defaults for the first).
typeset -a est=(5 5 180 10 20 5)
if [[ -r $times_file ]]; then
  saved=(${(f)"$(<$times_file)"})
  (( ${#saved} == ${#names} )) && est=($saved)
fi
update_est=${est[1]}
(( pull )) || est[1]=0
total=0; for s in $est; do (( total += s > 0 ? s : 1 )); done
typeset -a took=($est)
tty=0; [[ -t 1 ]] && tty=1
current=0 step_start=0 shown=-1

percent() {  # overall percent, partway through the current step
  local before=0 i elapsed=$(( EPOCHREALTIME - step_start ))
  for (( i = 1; i < current; i++ )); do (( before += est[i] > 0 ? est[i] : 1 )); done
  local share=$(( est[current] > 0 ? est[current] : 1 ))
  (( elapsed > share * 0.95 )) && elapsed=$(( share * 0.95 ))
  print $(( int((before + elapsed) * 100 / total) ))
}

show() {  # $1: percent
  local p=$1 label="[$current/${#names}] ${names[current]}"
  if (( tty )); then
    local bar= fill=$(( p * 24 / 100 ))
    repeat $fill bar+=█
    repeat $(( 24 - fill )) bar+=░
    printf '\r\e[K%s %3d%% %s' "$bar" $p "$label"
  elif (( p / 10 != shown / 10 || shown < 0 )); then
    print "[$current/${#names}] $p% ${names[current]}"
  fi
  shown=$p
}

begin() {  # starts step $1
  (( current )) && took[current]=$(( int(EPOCHREALTIME - step_start + 0.5) ))
  current=$1 step_start=$EPOCHREALTIME shown=-1
  show $(percent)
}

run() {  # runs a command in the background, ticking the bar until it ends
  "$@" >>"$log" 2>&1 &
  local pid=$!
  while kill -0 $pid 2>/dev/null; do
    show $(percent)
    sleep 1
  done
  wait $pid
}

finish() {
  took[current]=$(( int(EPOCHREALTIME - step_start + 0.5) ))
  (( pull )) || took[1]=$update_est
  print -l $took >"$times_file"
  (( tty )) && printf '\r\e[K'
  print "[done] 100% Launched"
}

TRAPZERR() {
  (( current )) || return
  (( tty )) && printf '\r\e[K'
  print "[failed] ${names[current]}"
  print "Last lines of $log:" >&2
  tail -15 "$log" >&2
}

note() {  # a result line, kept clear of the bar
  (( tty )) && printf '\r\e[K'
  print "$@"
}

# --- 1. Move the build worktree to origin/main ----------------------------------
# It's a throwaway tree, so it's forced; build/ and .dart_tool/ are kept so the
# build is incremental.

if (( pull )); then
  begin 1
  run git -C "$repo" fetch --quiet origin main
  before=$(git rev-parse --short HEAD)
  run git checkout --quiet --detach --force origin/main
  run git clean -fdq -e build -e .dart_tool -e ios/Pods
  after=$(git rev-parse --short HEAD)
  [[ $before == $after ]] && note "main: already up to date ($after)" ||
    note "main: $before -> $after"
fi

# --- 2. Build -------------------------------------------------------------------

begin 2
run flutter pub get
begin 3
run flutter build ios --simulator --debug
app="$tree/build/ios/iphonesimulator/Runner.app"

# --- 3. A wiped simulator -------------------------------------------------------

begin 4
type_id=$(xcrun simctl list devicetypes -j | python3 -c '
import json, sys
for t in json.load(sys.stdin)["devicetypes"]:
    if t["name"] == sys.argv[1]: print(t["identifier"]); break
' "$device_type")
if [[ -z $type_id ]]; then
  note "No simulator device type named '$device_type'." >&2
  print "[failed] ${names[current]}"; exit 1
fi
# The dedicated simulator's udid and device type, if it exists.
found=$(xcrun simctl list devices -j | python3 -c '
import json, sys
for devs in json.load(sys.stdin)["devices"].values():
    for d in devs:
        if d["name"] == sys.argv[1] and d.get("isAvailable", True):
            print(d["udid"], d.get("deviceTypeIdentifier", "")); sys.exit()
' "$simulator")
udid=${found%% *} current_type=${found#* }
if [[ -n $udid && $current_type != $type_id ]]; then
  note "Replacing $simulator with a $device_type"
  xcrun simctl shutdown "$udid" >>"$log" 2>&1 || true
  run xcrun simctl delete "$udid"
  udid=
fi
if [[ -z $udid ]]; then
  runtime=$(xcrun simctl list runtimes -j | python3 -c '
import json, sys
rs = [r for r in json.load(sys.stdin)["runtimes"] if r["platform"] == "iOS" and r["isAvailable"]]
print(sorted(rs, key=lambda r: [int(x) for x in r["version"].split(".")])[-1]["identifier"])
')
  udid=$(xcrun simctl create "$simulator" "$type_id" "$runtime")
else
  xcrun simctl shutdown "$udid" >>"$log" 2>&1 || true
  run xcrun simctl erase "$udid"
fi

begin 5
run xcrun simctl boot "$udid"
run xcrun simctl bootstatus "$udid"

# --- 4. Install and launch: no save, so the jar starts brand new ----------------

begin 6
run xcrun simctl install "$udid" "$app"
run xcrun simctl launch "$udid" "$bundle"

finish
print "simulator: $simulator ($udid), wiped and booted"
print "launched:  $bundle at $(git log --oneline -1)"
print "UDID=$udid"
