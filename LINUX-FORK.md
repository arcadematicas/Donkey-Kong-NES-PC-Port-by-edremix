# Linux build + arcade audio (arcadematicas fork)

Changes on top of upstream, in `src/dk_host_extras.c`:

- **Current-engine compatibility** - `cyc_host_monitor_format()` /
  `cyc_host_set_monitor_format()` no longer exist in nesrecomp; the Display
  "Monitor format" row now uses `cyc_video_mode()` / `cyc_video_set_mode()`
  (0..3 = stock 4:3 / 16:9 / 21:9 / 32:9).
- **Arcade audio overlay** - see below.
- **Audio switch in the recomp-ui menu** - Audio -> Music & SFX:
  `Arcade (replace NES)` / `NES original`, persisted in `config.ini`
  `[Game] ArcadeAudio = 1|0` (load_setting / save_settings).

## Linux build

Same dependency checkouts as BUILDING.md (`tools/source-checkout/nesrecomp-master`,
`tools/recomp-ui`, `tools/recomp-achievements` at 3b95f14).

1. Build the host recompiler:

       cmake -S tools/source-checkout/nesrecomp-master/recompiler \
             -B build/recompiler -G Ninja
       cmake --build build/recompiler --target NESRecomp

2. Configure and build the port:

       cmake -S . -B build -G Ninja \
         -DNESRECOMP_ENGINE_ROOT="$PWD/tools/source-checkout/nesrecomp-master" \
         -DNESRECOMP_HOST_COMPILER="$PWD/build/recompiler/NESRecomp" \
         -DDK_NORMAL_ROM="$PWD/../roms/dk-worldrev1.nes" \
         -DDK_ORIGINAL_EDITION_ROM="$PWD/../roms/dkoe.nes" \
         -DNESRECOMP_RECOMP_UI="$PWD/tools/recomp-ui" \
         -DDK_HEADLESS=OFF
       cmake --build build --parallel

   `-DNESRECOMP_RECOMP_UI=...` on the command line is required: this project
   uses `cmake_minimum_required(VERSION 3.20)` (CMP0126 OLD), so
   `set(NESRECOMP_RECOMP_UI "" CACHE ...)` in `runner/cyc/project.cmake` drops
   the normal variable set by this CMakeLists, and a fresh configure would
   build without the recomp-ui launcher/menu.

3. ROMs (hashes from `build-variants.ps1`, headered .nes):

   - `dk-worldrev1.nes` - World Rev 1, SHA1 `6F0AE51888043F04D8AAA8AAB005B9B6CE1DFE81`
   - `dkoe.nes` - Original Edition, SHA1 `EE3603417CCB2058866B6C16396503609EF272AE`
     (EU VC payload + plain iNES 1.0 header `4e45531a 02043000...`)
   - "Donkey Kong (World) (Rev A)" has the same payload as World Rev 1
     (`SHA1(data) d222dbba...`, CRC32 `6f97c721`); only the iNES header differs.

Run: `./build/DonkeyKongNES <rom.nes>` (window); headless options as in the
runner usage (`--frames`, `--screenshot`, `--present-out`, `--wav-out`).
Headless needs `--mods-root <dir>` to read a mod catalog; the window reads
`<exe>/mods` automatically.

## Arcade audio overlay

The arcade board has no sound chip (i8035 + DAC); the clips are PCM
recordings. `frame_begin`:

- `audio_rate = 44100` + an `audio_mix` callback (own tiny mixer);
- mutes the NES APU: `cyc_mod_set_apu_audio_mute(0x1F)`;
- reads the game's sound-RAM flags (Donkey-Kong-NES-Disassembly / Data Crystal)
  and plays the matching clip.

| RAM | bit/value | clip |
| --- | --- | --- |
| `$FD` fanfares | `01` GameStart | `intro1` |
| `$FD` | `08` PhaseStart | `howhigh` |
| `$FD` | `20` Score | `itemget` |
| `$96` Mario status | `04` jump | `jump` |
| `$96` | `FF` dead | `death` |
| `$FE` | `80` Hit, `01` Fall | `jumpbar` (approximation) |
| `$FF` | `04` jump, `08` step | `jump` / `walking` |
| `$06A3` current music | `02`/`10` 25M/100M | `bacmusic` (loop) |
| `$06A3` | `40` Hammer | `hammer` (loop) |
| `$06A3` | `20` HurryUp | `bacmusic` (loop) |

The first frame only records the flags: power-on RAM is garbage (0x0F/0xF0)
and must not be read as a rising edge.

Mixing: per-voice gain (loops/music 85%, SFX 100%) plus a soft tanh-like
limiter (linear to +/-27000, asymptote to +/-32767) instead of the old hard
clamp, so overlapping voices do not clip audibly. The loop gain was raised
from 60% (music was too quiet next to the one-shots) and the limiter knee
from 24000 to 27000 (less aggressive; hammer+music stays under the knee).
**Loop crossfade**: over the last ~10 ms (441 samples) of a looping clip the
tail is blended out while the head fades in, so the wrap seam is continuous.
`bacmusic` is only ~1.16 s and wraps ~0.86 times per second; the old hard
wrap was a -222 sample step (the "choppy music" click). Verified headless:
seam step -222 -> smooth ramp, music-only rms 2134 -> 2864, peak 29443 (no
hard clamp). Loops (hammer/bgm) are stopped on death ($96==0xFF or $FF&01
edge) and on phase change ($FD&08 edge), not only when $06A3 changes.
Walking ($FF&08) uses a sticky latch: any frame where the bit is seen counts
as one step (the raw transient value can miss steps), consumed so the next
step re-arms.

Validate headless with `scripts/test-audio.sh` (needs the game-folder binary,
since clips load from `<exe dir>/arcade`): it runs `--wav-out` with
`SDL_VIDEODRIVER=dummy` and checks non-silence + energy in the clip windows.

Clips live in `<exe dir>/arcade/<name>.pcm` (mono s16le 44.1 kHz):
`walking jump jumpbar itemget death hammer howhigh intro1 intro1_long bacmusic`.
`scripts/fetch_arcade_audio.sh` downloads the arcade WAVs (classicgaming.cc)
and converts them with ffmpeg. Without the files the game is silent in arcade
mode. `DK_NO_ARCADE=1` (env) or the menu row switches back to the NES APU
audio; the menu choice persists in `config.ini`.

## HD texture pack

A community Mesen HD pack works through the `HD_PACKS` mod path
(`mods/packages/<id>/<version>/` with `manifest.toml` + `pack/hires.txt`),
e.g. mkwong98's "Donkey Kong (JU) HD Pack" (nesdev thread t=17561). Its
`<supportedRom>` is World (Rev A) = World Rev 1 data, so it matches.
`scripts/gen_dk_hdpack.py <rom.nes> <out-dir>` generates a palette-aware 4x
pack from the CHR + the palette tables in the PRG.

Diagnosis (debug `NESRECOMP_HDPACK_DEBUG=1`, BG unmatched -> magenta): the
pack loads cleanly (ver=101, scale=4, 20 imgs, 951 tiles, 1049 conditions,
4 backgrounds, CHR-ROM index match; no missing images; every `<tile>` CHR
index 0..511 is in range for the 4 KB CHR). In gameplay ~17% of tiles match
(the pack redraws Mario/barrels/buildings/etc.; the black BG stays native by
design). **Known gap: the title-screen logo does not match** - on the title
screen only the lower text band matches, the logo area (top) is magenta.
Fixing it needs the logo's actual tile index + palette and a condition that
points at the existing logo art (`dk.png` / `donkeykong01.png`); that is pack
authoring, not a quick fix, and third-party PNGs must not be committed.
