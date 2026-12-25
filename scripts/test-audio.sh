#!/usr/bin/env bash
# Headless audio validation for the arcade overlay.
#
# Runs the port binary with the ROM + an input file and --wav-out, then checks:
#   (a) the WAV is not silent,
#   (b) energy appears in the windows where the expected clips fire
#       (intro fanfare right after START, music/loop afterwards).
# Runs without a display (SDL_VIDEODRIVER=dummy).
#
# Usage: scripts/test-audio.sh [rom] [input] [binary] [wav-out]
# Defaults use the workspace layout (rom ../roms, input ../dk-input.txt) and
# the game-folder binary, because the arcade clips load from <exe dir>/arcade
# (build-dk/ has no arcade/ next to it). Rebuild + copy the binary first:
#   cmake --build .../build-dk --parallel && cp .../build-dk/DonkeyKongNES "<game>/DonkeyKongNES"
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
PORT="$(cd "$SCRIPT_DIR/.." && pwd)"
WS="$(cd "$PORT/.." && pwd)"                 # dk-recomp-x86_64
GAME="$(cd "$WS/.." && pwd)"                 # "donkey kong" game folder

ROM="${1:-$WS/roms/dk-worldrev1.nes}"
INPUT="${2:-$WS/dk-input.txt}"
BIN="${3:-$GAME/DonkeyKongNES}"
OUT="${4:-/tmp/dk-audio-test.wav}"
FRAMES="${FRAMES:-900}"

export SDL_VIDEODRIVER=dummy   # no display needed

[ -f "$ROM" ] || { echo "FAIL: ROM not found: $ROM" >&2; exit 1; }
[ -f "$INPUT" ] || { echo "FAIL: input not found: $INPUT" >&2; exit 1; }
[ -x "$BIN" ] || { echo "FAIL: binary not found: $BIN" >&2; exit 1; }

echo "== run (headless, no display) =="
"$BIN" "$ROM" --mods-root "$GAME/mods" --frames "$FRAMES" \
    --input "$INPUT" --wav-out "$OUT"

[ -f "$OUT" ] || { echo "FAIL: no WAV produced" >&2; exit 1; }

# Clips live in <game folder>/arcade/*.pcm; warn if some are missing.
missing=0
for name in walking jump jumpbar itemget death hammer howhigh intro1 intro1_long bacmusic; do
    [ -f "$GAME/arcade/$name.pcm" ] || { echo "WARN: missing clip arcade/$name.pcm"; missing=$((missing+1)); }
done
[ "$missing" -eq 0 ] || echo "WARN: $missing clips missing (game will be partially silent)"

python3 - "$OUT" <<'EOF'
import sys, wave, struct

path = sys.argv[1]
w = wave.open(path, 'rb')
rate, nch, width, nframes = w.getframerate(), w.getnchannels(), w.getsampwidth(), w.getnframes()
data = w.readframes(nframes)
samples = struct.unpack('<%dh' % nframes, data)

failures = []
def check(label, ok):
    print(("PASS " if ok else "FAIL ") + label)
    if not ok:
        failures.append(label)

# (a) not silent
peak = max((abs(s) for s in samples), default=0)
rms = (sum(s * s for s in samples) / max(nframes, 1)) ** 0.5
print("wav: %d Hz, %d ch, %d frames, peak=%d, rms=%.0f" % (rate, nch, nframes, peak, rms))
check("(a) WAV is not silent (rms > 200)", rms > 200)
print("peak=%d (hard clamp would pin at 32767; soft limiter stays below)" % peak)

# (b) clip signatures: energy in the trigger windows (START at frame 30 ->
# intro fanfare ~0.5s; music/loops keep playing afterwards).
def win_rms(t0, t1):
    a, b = int(t0 * rate), min(int(t1 * rate), nframes)
    if b <= a:
        return 0.0
    seg = samples[a:b]
    return (sum(s * s for s in seg) / len(seg)) ** 0.5

for label, t0, t1, need in [
    ("(b) intro fanfare window 0.5-2.0s", 0.5, 2.0, 1000),
    ("(b) music/loop window 3.0-9.0s", 3.0, 9.0, 500),
]:
    r = win_rms(t0, t1)
    check("%s (rms %.0f >= %d)" % (label, r, need), r >= need)

if failures:
    print("RESULT: FAIL (%d)" % len(failures))
    sys.exit(1)
print("RESULT: PASS")
EOF