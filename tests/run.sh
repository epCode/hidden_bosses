#!/bin/bash
# Self-test: starts the Luanti client in singleplayer on Mineclonia with
# this mod and the hb_test harness, runs every test, prints the results.
# Needs a display.
#   tests/run.sh [timeout_seconds] [only_test]
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
MOD=$(dirname "$HERE")
LUANTI_DIR=${LUANTI_DIR:-$(cd "$MOD/../.." && pwd)}
GAME_PATH=${HB_GAME_PATH:-$LUANTI_DIR/games/dep}
GAME=${HB_GAME:-mineclonia_}
TIMEOUT=${1:-300}
ONLY=${2:-}
BIN=$LUANTI_DIR/bin/luanti
TMP=${HB_TEST_TMP:-${TMPDIR:-/tmp}}/hb_test
rm -rf "$TMP"; mkdir -p "$TMP/world/worldmods"
cp -r "$HERE/hb_test" "$TMP/world/worldmods/"
cat > "$TMP/world/world.mt" <<EOW
gameid = $GAME
backend = sqlite3
player_backend = sqlite3
auth_backend = sqlite3
load_mod_mcla_hidden_bosses = true
EOW
cat > "$TMP/client.conf" <<EOC
screen_w = 960
screen_h = 600
fullscreen = false
pause_on_lost_focus = false
enable_sound = false
mg_name = flat
creative_mode = false
enable_damage = true
mcla_hidden_bosses_chance = 1
mcla_hidden_bosses_hostile_chance = 1
hb_test_only = $ONLY
${EXTRA_CONF:-}
EOC
LOG=$TMP/client.log; : > "$LOG"
LUANTI_GAME_PATH=$GAME_PATH "$BIN" --config "$TMP/client.conf" --logfile "$LOG" --go --world "$TMP/world" --name tester >/dev/null 2>&1 &
PID=$!
for _ in $(seq 1 "$TIMEOUT"); do
	grep -q "HB_TEST DONE\|ServerError\|ModError\|Runtime error" "$LOG" && break
	sleep 1
done
sleep 0.5; kill $PID 2>/dev/null; sleep 1; kill -9 $PID 2>/dev/null
grep -h "HB_TEST\|ERROR\[\|WARNING\[.*mcla_hidden\|Runtime error\|stack traceback" "$LOG" | sed 's/.*: HB_TEST/HB_TEST/'
grep -q "HB_TEST DONE pass=[0-9]* fail=0" "$LOG"
