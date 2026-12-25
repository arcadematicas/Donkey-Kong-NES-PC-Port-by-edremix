# AGENTS.md — port PC de Donkey Kong NES (fork arcadematicas)

Guía para seguir mejorando este proyecto (para agentes y personas).

## Qué es

- Port nativo (recompilación estática de NES) de Donkey Kong NES: este repo es
  un fork de `edremix/Donkey-Kong-NES-PC-Port-by-edremix` sobre el motor
  NESRecomp (`mstan/nesrecomp`) + `mstan/recomp-ui` + `elripalda/RecompAchievements`
  (revisión 3b95f14).
- Fork: https://github.com/arcadematicas/Donkey-Kong-NES-PC-Port-by-edremix
  (`origin` = edremix upstream, `arcadematicas` = nuestro fork).
- Cambios propios: ver `LINUX-FORK.md` (build Linux, audio arcade, opción de
  audio en el menú, notas de HD pack).

## Dónde está todo (PC: 192.168.4.60, usuario fransis)

- Carpeta "juego": `/run/media/fransis/ROMS16TB/decomps/donkey kong/`
  - `DonkeyKongNES` (binario), `jugar.sh` (`./jugar.sh [world|original]`),
    `config.ini`, `arcade/*.pcm`, `mods/` (packs HD + `state.toml`), `assets/`.
- Workspace: `.../dk-recomp-x86_64/`
  - `port/` = este repo (git)
  - `build-dk/` = build del port (genera `DonkeyKongNES`)
  - `build-recompiler/` = NESRecomp host (target `NESRecomp`)
  - `roms/`: `dk-worldrev1.nes`, `dkoe.nes`
  - `downloads/`, `mkwong98/` (pack HD), `hdpack-src/` (pack generado),
    `dkdisasm/` (disassembly RussianManSMWC), `backups/`, `gen_dk_hdpack.py`
  - logs/capturas/WAV de prueba: `build*.log`, `run*.log`, `shot-*.png`, `*.wav`
- El portátil no compila: se trabaja por ssh en el PC
  (`ssh -o BatchMode=yes fransis@192.168.4.60 "bash -s" <<'EOF' ...`).
  No hay display por ssh: no se puede probar la ventana ni el menú.

## Compilar

Dependencias ya clonadas en `port/tools/`: `source-checkout/nesrecomp-master`
(con submodules), `recomp-ui`, `recomp-achievements` (3b95f14).

    # 1) recompilador host (solo si se actualiza el motor)
    cmake -S port/tools/source-checkout/nesrecomp-master/recompiler \
          -B build-recompiler -G Ninja
    cmake --build build-recompiler --target NESRecomp

    # 2) port  (¡-DNESRECOMP_RECOMP_UI=... es obligatorio, ver trampas!)
    cmake -S port -B build-dk -G Ninja \
      -DNESRECOMP_ENGINE_ROOT="$PWD/port/tools/source-checkout/nesrecomp-master" \
      -DNESRECOMP_HOST_COMPILER="$PWD/build-recompiler/NESRecomp" \
      -DDK_NORMAL_ROM="$PWD/roms/dk-worldrev1.nes" \
      -DDK_ORIGINAL_EDITION_ROM="$PWD/roms/dkoe.nes" \
      -DNESRECOMP_RECOMP_UI="$PWD/port/tools/recomp-ui" \
      -DDK_HEADLESS=OFF
    cmake --build build-dk --parallel
    cp build-dk/DonkeyKongNES "/run/media/fransis/ROMS16TB/decomps/donkey kong/DonkeyKongNES"

## Probar (headless)

    cd "/run/media/fransis/ROMS16TB/decomps/donkey kong"
    ./DonkeyKongNES dk-recomp-x86_64/roms/dk-worldrev1.nes \
      --mods-root "$PWD/mods" --frames 900 \
      --input dk-recomp-x86_64/dk-input.txt \
      --present-out /tmp/shot.png --wav-out /tmp/out.wav

- `--screenshot` = framebuffer nativo 256x240; `--present-out` = lo que
  presenta la ventana (con HD pack = 1024x960).
- Headless NO lee `config.ini` (las opciones del menú son solo de ventana);
  para el audio NES en headless: `DK_NO_ARCADE=1`.
- `--input` = líneas `<frame> [BOTONES]` (A B SELECT START UP DOWN LEFT RIGHT).
- `--mem-frame N --mem-out F` = volcado de RAM (2KB) al final del frame N.
- `NESRECOMP_HDPACK_DEBUG=1` = BG sin casar en magenta (diagnóstico del pack).
- El código de audio se valida comparando firmas de `arcade/*.pcm` dentro de
  `--wav-out` (ojo: si hay voces solapadas, los bytes son la suma); automatizado
  en `scripts/test-audio.sh` (sin display).

## ROMs y datos

- `dk-worldrev1.nes`: World Rev 1, SHA1 `6F0AE51888043F04D8AAA8AAB005B9B6CE1DFE81`.
- `dkoe.nes`: Original Edition, SHA1 `EE3603417CCB2058866B6C16396503609EF272AE`
  (= datos EU VC + cabecera iNES 1.0 `4e45531a 02043000...`).
- "World (Rev A)" = mismos datos que World Rev 1 (solo cambia la cabecera);
  el pack HD de mkwong98 la usa como `<supportedRom>`.
- No commitear ROMs, PCM arcade ni packs HD de terceros:
  `scripts/fetch_arcade_audio.sh` y `scripts/gen_dk_hdpack.py` los reproducen.

## Trampas conocidas (no repetir)

- **CMP0126**: `CMakeLists.txt` usa `cmake_minimum_required(VERSION 3.20)`;
  sin `-DNESRECOMP_RECOMP_UI=...` en el configure, `project.cmake` anula la
  variable normal y el build sale SIN recomp-ui (sin launcher ni menú).
- El motor actual ya no tiene `cyc_host_monitor_format()` /
  `cyc_host_set_monitor_format()` -> usar `cyc_video_mode()` /
  `cyc_video_set_mode()` (0..3 = stock/16:9/21:9/32:9).
- La RAM al encender es basura (`0x0F`/`0xF0`): el primer frame solo toma
  baseline, no debe leerse como flanco.
- Las flags de sonido (`$FD/$FE/$FF`) son transitorias y a veces no llegan al
  borde de frame. Para muerte usar `$96 == 0xFF` (persiste).
- El APU se silencia cada frame con `cyc_mod_set_apu_audio_mute(0x1F)`.
- El launcher recomp-ui necesita ventana/GL: con `SDL_VIDEODRIVER=dummy` falla
  al crear ventana (rc=2); no se puede abrir el menú por ssh.
- `nes_mod_audio_*` (mod_audio.c) NO está linkado en este build; el overlay
  usa un mixer propio en `audio_mix`.
- Flags de sonido en `$FC..$FF`; música actual en `$06A3` (tabla en
  `LINUX-FORK.md` y `dkdisasm`).

## Lo que ya está hecho (no romper)

- `src/dk_host_extras.c`: monitor format vía cyc_video, overlay de audio arcade
  (10 clips + disparo por RAM), fila de menú `dk.arcade_audio`
  (CHOICE Arcade/NES) y persistencia en `config.ini [Game] ArcadeAudio`.
- Audio arcade mejorado: ganancia por voz (loops 85 / SFX 100), limitador
  suave (asíntota a ±32767, rodilla ±27000) en vez del clamp duro; **crossfade
  de ~10 ms en el punto de loop** de los clips en bucle (bacmusic ~1,16 s gira
  ~0,86/s; el wrap duro era un paso de -222 = música entrecortada). Loops
  parados al morir ($96==0xFF / flanco $FF&01) y al cambiar de fase (flanco
  $FD&08); walking con latch sticky de `$FF&08` (no se pierden pasos).
  Verificado headless: seam -222 -> rampa suave, rms música 2134->2864, peak
  29443 (sin clamp duro).
- `scripts/test-audio.sh`: validación headless del audio (`--wav-out` sin
  display, comprueba no-silencio + energía en las ventanas de los clips).
- HD pack por ruta de mods: `mods/packages/dk-hd-mkwong98/1.0.0/`
  (`manifest.toml` + `pack/hires.txt` + PNGs); `state.toml` lo selecciona.
  El pack generado (`dk-hd4x`) sigue instalado como alternativa.
- `LINUX-FORK.md` documenta todo lo anterior.

## Próximos pasos sugeridos

- Audio arcade:
  - clips propios para Hit/Fall (hoy `jumpbar` como aproximación) y `walking`
    por estado/movimiento (hecho: latch sticky de `$FF&08`).
  - volumen: hecho (ganancia por voz loops 85 + limitador suave rodilla 27000
    + crossfade de loop; música ya no queda floja ni chopera).
  - completar fanfarrias (PhaseComplete `$02`, KongDefeated `$04`,
    KongFalling `$10`, GamePause `$40`) con los WAV que existan
    (classicgaming.cc solo publica los 10 clips actuales; el resto da 404).
  - parar loops al morir / cambiar de fase: hecho.
  - bucle de música MÁS largo: pendiente. Zophar tiene "Stage 1 BGM" de 15,6 s
    (fi.zophar.net/.../06 Stage 1 BGM.mp3) pero es otra interpretación (corr
    0,45 con bacmusic) y desvanece al final; no adoptado sin oído. El
    crossfade del clip actual es el arreglo fiable.
- Menú: revisar persistencia de "Monitor format"; añadir fila de volumen.
- HD pack: el logo del título NO casa (diagnóstico hecho: solo casa la banda
  inferior de texto; el logo superior sale magenta). Arreglar = hallar el tile
  + paleta reales del logo y una condición que apunte al arte ya existente
  (`dk.png`/`donkeykong01.png`); es authoring del pack, no un fix rápido, y no
  se commitean PNGs de terceros. Usar `NESRECOMP_HDPACK_DEBUG=1`.
- Pruebas: hecho `scripts/test-audio.sh` (`--wav-out` sin display); falta
  validar `--present-out` (1024x960 con HD) sin display.
- Script de build Linux (`scripts/build-linux.sh`) y README en español.

## Convenciones

- Cambios pequeños y comentados; commit en `main` del fork y push a
  `arcadematicas` (no al repo de edremix ni a otros proyectos como calvOS).
- Actualizar `LINUX-FORK.md` y este `AGENTS.md` cuando se cambie el
  comportamiento o se añadan requisitos.
