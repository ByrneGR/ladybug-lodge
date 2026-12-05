#!/bin/zsh
# Usage: bench.sh <out-dir> levels...
out=$1; shift
mkdir -p $out
cd "${APP_DIR:-$(dirname "$0")/../../..}"
for n in "$@"; do
  flutter build macos --profile --dart-define=STRESS=$n >/dev/null 2>&1 || { echo "build $n failed"; exit 1; }
  app=build/macos/Build/Products/Profile/little_critters.app/Contents/MacOS/little_critters
  $app > $out/stress_$n.log 2>&1 &
  pid=$!
  sleep 25
  kill $pid 2>/dev/null; wait $pid 2>/dev/null
  echo "== $n"; grep -E '\[load\]|\[frames\]' $out/stress_$n.log | tail -4
done
