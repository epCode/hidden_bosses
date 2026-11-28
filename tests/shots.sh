#!/bin/bash
# Screenshots of every boss awakening and at full size, plus the reward
# icons, to look at by eye. Needs X11, xdotool and ImageMagick.
#   tests/shots.sh [outdir] [only_boss]
# Writes one PNG per shot and sheet.jpg with all of them.
set -u
HERE=$(cd "$(dirname "$0")" && pwd)
MOD=$(dirname "$HERE")
LUANTI_DIR=${LUANTI_DIR:-$(cd "$MOD/../.." && pwd)}
GAME_PATH=${HB_GAME_PATH:-$LUANTI_DIR/games/dep}
GAME=${HB_GAME:-mineclonia_}
OUT=${1:-${TMPDIR:-/tmp}/hb_shots}
ONLY=${2:-}
BIN=$LUANTI_DIR/bin/luanti
rm -rf "$OUT"; mkdir -p "$OUT/world/worldmods"
cp -r "$HERE/hb_test" "$OUT/world/worldmods/"
cat > "$OUT/world/world.mt" <<EOW
gameid = $GAME
backend = sqlite3
player_backend = sqlite3
auth_backend = sqlite3
load_mod_mcla_hidden_bosses = true
EOW
cat > "$OUT/client.conf" <<EOC
screen_w = 960
screen_h = 600
fullscreen = false
pause_on_lost_focus = false
enable_sound = false
fps_max_unfocused = 60
mg_name = flat
fixed_map_seed = 1
time_speed = 0
hb_test_mode = shots
hb_test_only = $ONLY
${EXTRA_CONF:-}
EOC
LOG=$OUT/client.log; : > "$LOG"
LUANTI_GAME_PATH=$GAME_PATH "$BIN" --config "$OUT/client.conf" --logfile "$LOG" --go --world "$OUT/world" --name tester >/dev/null 2>&1 &
PID=$!
WID=""
end=$((SECONDS + ${HB_SHOTS_TIMEOUT:-600}))
tail -n +1 -F "$LOG" 2>/dev/null | while read -r line; do
	case $line in
	*"HB_SHOT "*)
		label=${line##*HB_SHOT }
		[ -z "$WID" ] && WID=$(xdotool search --pid $PID 2>/dev/null | tail -1)
		import -window "$WID" "$OUT/$label.png" 2>/dev/null && echo "shot $label";;
	*"HB_STATE "*) echo "  ${line##*HB_STATE }";;
	*HB_DONE*) break;;
	*ServerError*|*ModError*) echo "$line"; break;;
	esac
	[ $SECONDS -gt $end ] && break
done
kill $PID 2>/dev/null; sleep 1; kill -9 $PID 2>/dev/null
if ls "$OUT"/*.png >/dev/null 2>&1; then
	montage -label '%t' "$OUT"/*.png -tile 4x -geometry 480x300+4+4 -pointsize 14 "$OUT/sheet.jpg" 2>/dev/null
	echo "sheet: $OUT/sheet.jpg"
fi
