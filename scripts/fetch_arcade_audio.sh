#!/usr/bin/env bash
# Fetch the Donkey Kong arcade sound WAVs and convert them to the PCM clips
# the overlay loads: mono s16le 44100 Hz in <game-dir>/arcade/<name>.pcm.
set -euo pipefail
out="${1:-arcade}"
base="https://classicgaming.cc/classics/donkey-kong/sound-files"
mkdir -p "$out"
for n in walking jump jumpbar itemget death hammer howhigh intro1 intro1_long bacmusic; do
  tmp="$(mktemp -d)"
  curl -fsSL -o "$tmp/$n.zip" "$base/$n.zip"
  unzip -q -o "$tmp/$n.zip" -d "$tmp"
  ffmpeg -y -loglevel error -i "$tmp/$n/$n.wav" -ac 1 -ar 44100 -f s16le "$out/$n.pcm"
  rm -rf "$tmp"
  echo "wrote $out/$n.pcm"
done
