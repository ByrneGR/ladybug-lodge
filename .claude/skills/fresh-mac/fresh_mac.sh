#!/bin/zsh
# Builds the latest origin/main as a release Mac app and opens it: the game at
# full speed, as players will feel it (the iOS simulator only runs Flutter's
# slower debug build).
#
#   fresh_mac.sh                  update, build, open as a brand-new player
#                                 (the save wiped: the ladybug arrives as an egg)
#   fresh_mac.sh --state keep     keep the Mac app's save as it is
#   fresh_mac.sh --state <file>   open with this save: a JSON file holding the
#                                 whole save (sections garden, nursery,
#                                 settings), as the game writes it
#   fresh_mac.sh --no-pull        skip the update (build what the build
#                                 worktree has now)
#
# Builds in the same throwaway worktree as fresh-sim (../ladybug-lodge-sim,
# detached at origin/main), never touching the main folder's branch or any
# chat's worktree. Don't run both skills at once: they share that tree.
#
# Progress: in a terminal it draws a bar. Otherwise it prints one line per
# step and per 10% (`[3/4] 42% Building the app`), ending in `[done] 100%`
# or `[failed] <step>`. Percentages are estimated from how long each step
# took last time (kept in the build worktree's build/fresh-mac-times).
set -euo pipefail
zmodload zsh/datetime zsh/mathfunc

usage() { echo "Usage: fresh_mac.sh [--no-pull] [--state new|keep|<save.json>]" >&2; exit 2; }
pull=1 state=new
while (( $# )); do
  case $1 in
    --no-pull) pull=0 ;;
    --new-player) state=new ;;  # the default; kept for old habits
    --state) (( $# > 1 )) || usage; state=$2; shift ;;
    --state=*) state=${1#--state=} ;;
    *) usage ;;
  esac
  shift
done
case $state in
  new|keep) ;;
  *)
    # A save file: check it before spending minutes on a build.
    [[ -r $state ]] || { echo "No save file at $state" >&2; print "[failed] Reading the save"; exit 1; }
    state=${state:A}
    python3 -I -c 'import json, sys
try:
    ok = isinstance(json.load(open(sys.argv[1])), dict)
except ValueError as e:
    sys.exit(f"Not JSON: {e}")
ok or sys.exit("The save must be a JSON object.")' "$state" ||
      { echo "$state isn't a save the game can read (a JSON object)." >&2; print "[failed] Reading the save"; exit 1; }
    ;;
esac

bundle=com.byrnegr.littleCritters
repo=${$(git -C "${0:A:h}" rev-parse --path-format=absolute --git-common-dir):h}
tree=${repo:h}/ladybug-lodge-sim
app=$tree/build/macos/Build/Products/Release/little_critters.app
save=$HOME/Library/Containers/$bundle/Data/Library/Preferences/$bundle.plist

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
log=$tree/build/fresh-mac.log
times_file=$tree/build/fresh-mac-times
: >"$log"

# --- Progress -------------------------------------------------------------------

names=("Updating main" "Getting packages" "Building the app" "Opening it")
# Seconds each step takes, from the last run (defaults for the first).
typeset -a est=(5 5 120 5)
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
  print "[done] 100% Opened"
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
  run git clean -fdq -e build -e .dart_tool -e ios/Pods -e macos/Pods
  after=$(git rev-parse --short HEAD)
  [[ $before == $after ]] && note "main: already up to date ($after)" ||
    note "main: $before -> $after"
fi

# --- 2. Build -------------------------------------------------------------------

begin 2
run flutter pub get
begin 3
run flutter build macos --release

# --- 3. Open it: quit the copy that's running (the old build) first -------------

begin 4
quit_running() {
  pkill -f "$app/Contents/MacOS/" || return 0
  local i
  for (( i = 0; i < 50; i++ )); do
    pgrep -f "$app/Contents/MacOS/" >/dev/null || return 0
    sleep 0.1
  done
}
quit_running
if [[ $state != keep ]]; then
  # Through cfprefsd, which caches the save; then the file itself.
  defaults delete "${save%.plist}" >>"$log" 2>&1 || true
  rm -f "$save"
  if [[ $state == new ]]; then
    note "save: wiped (new player)"
  else
    # shared_preferences keeps each key under a `flutter.` prefix.
    mkdir -p "${save:h}"
    defaults write "${save%.plist}" flutter.critters_v2 -string "$(<$state)" >>"$log" 2>&1
    note "save: $state"
  fi
else
  note "save: kept"
fi
run open "$app"

finish
print "opened:  $app"
print "at:      $(git log --oneline -1)"
