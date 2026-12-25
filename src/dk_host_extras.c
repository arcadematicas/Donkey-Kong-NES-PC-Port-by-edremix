#include "cyc_host_extras.h"
#include "cyc_mod.h"
#include <rl_achievements.h>
#include <rl_retroachievements.h>
#include <stdio.h>
#include <stdlib.h>
#include <string.h>
#include <time.h>
#include <unistd.h>
#include "cyc_core.h"

#ifdef CYC_WITH_RECOMP_UI
#include "recomp_runtime_ui.h"
#include "cyc_ui.h"
#include "cyc_video.h"

static int arc_audio_off(void);
static void arc_audio_set(int off);

static const char *const monitor_formats[] = { "4:3", "16:9", "21:9", "32:9" };
static const char *const arcade_audio_choices[] = { "Arcade (replace NES)", "NES original" };
static const RecompRuntimeUiItem menu_items[] = {
    { "dk.arcade_audio", "Audio", "Music & SFX",
      "Arcade (replace NES): mute the NES APU and play the Donkey Kong arcade samples. NES original: untouched NES audio.",
      RECOMP_RUNTIME_UI_CHOICE, 0, 1, 1, arcade_audio_choices, 2, NULL },
    { "dk.monitor_format", "Display", "Monitor format",
      "Sets the window or fullscreen canvas. The game image keeps its selected aspect and the arcade bezel fills the extra space.",
      RECOMP_RUNTIME_UI_CHOICE, 0, 3, 1, monitor_formats, 4, NULL },
    { "ra.status", "Achievements", "Status", "RetroAchievements run in casual mode.",
      RECOMP_RUNTIME_UI_TEXT, 0, 0, 0, NULL, 0, NULL },
    { "ra.username", "Achievements", "Username", "Your RetroAchievements account name.",
      RECOMP_RUNTIME_UI_TEXT, 0, 0, 0, NULL, 0, NULL },
    { "ra.password", "Achievements", "Password", "Used only for sign-in and cleared immediately after the request.",
      RECOMP_RUNTIME_UI_TEXT, 0, 0, 0, NULL, 0, NULL },
    { "ra.signin", "Achievements", "Sign In", "Sign in to your RetroAchievements account.",
      RECOMP_RUNTIME_UI_ACTION, 0, 0, 0, NULL, 0, NULL },
    { "ra.signout", "Achievements", "Sign Out", "Forget the saved RetroAchievements sign-in.",
      RECOMP_RUNTIME_UI_ACTION, 0, 0, 0, NULL, 0, NULL },
    { "ra.list", "Achievements", "Set", "Shows the original Donkey Kong NES set when the selected ROM is recognized.",
      RECOMP_RUNTIME_UI_TEXT, 0, 0, 0, NULL, 0, NULL }
};

static char ra_username[96];
static char ra_password[128];
static char ra_status[192] = "Sign in to load the original achievement set.";
static char ra_list_summary[96] = "Waiting for RetroAchievements sign-in.";
static int ra_initialized;
static time_t ra_last_idle_second;

typedef struct { unsigned total, unlocked; } RaListCount;
static void ra_count_achievement(const rl_ra_achievement_t *achievement, void *ud)
{
    RaListCount *count = (RaListCount *)ud;
    if (!achievement || !count) return;
    ++count->total;
    if (achievement->unlocked) ++count->unlocked;
}

static uint32_t read_nes_ram(uint32_t address, uint8_t *buffer, uint32_t count, void *ud)
{
    uint32_t i;
    (void)ud;
    if (!buffer || address >= 0x800u) return 0;
    if (count > 0x800u - address) count = 0x800u - address;
    for (i = 0; i < count; ++i) {
        uint8_t value;
        if (!cyc_mod_peek_ok((uint16_t)(address + i), &value)) return i;
        buffer[i] = value;
    }
    return count;
}

static void ra_notice(const rl_ra_notice_t *notice, void *ud)
{
    char body[256];
    (void)ud;
    if (!notice) return;
    if (notice->kind == RL_RA_NOTICE_UNLOCK) {
        snprintf(ra_status, sizeof(ra_status), "Unlocked: %s (+%u points)", notice->title, notice->points);
        snprintf(body, sizeof(body), "%s\n+%u points", notice->title, notice->points);
    } else if (notice->kind == RL_RA_NOTICE_GAME_READY) {
        snprintf(ra_status, sizeof(ra_status), "%s: %s (casual)", notice->title, notice->text);
        snprintf(body, sizeof(body), "%s", notice->text);
    } else if (notice->text && notice->text[0]) {
        snprintf(ra_status, sizeof(ra_status), "%s%s%s", notice->title,
                 notice->title[0] ? ": " : "", notice->text);
        snprintf(body, sizeof(body), "%s", notice->text);
    } else if (notice->title && notice->title[0]) {
        snprintf(ra_status, sizeof(ra_status), "%s", notice->title);
        snprintf(body, sizeof(body), "%s", notice->title);
    } else {
        snprintf(ra_status, sizeof(ra_status), "RetroAchievements status updated.");
        snprintf(body, sizeof(body), "%s", ra_status);
    }
    cyc_ui_set_toast("RetroAchievements", body);
}

static void ra_init(void)
{
    const char *data_dir, *rom_path;
    if (ra_initialized) return;
    ra_initialized = 1;
    rl_ach_set_info("DonkeyKongNES", "1.0.0");
    rl_ach_init("nes", read_nes_ram, NULL);
    data_dir = getenv("NESRECOMP_RA_DATA_DIR");
    if (data_dir && data_dir[0]) rl_ra_set_data_dir(data_dir);
    rl_ra_on_notice(ra_notice, NULL);
    if (!rl_ra_enable("DonkeyKongNES", "1.0.0")) {
        snprintf(ra_status, sizeof(ra_status), "RetroAchievements is unavailable in this build.");
        return;
    }
    rom_path = getenv("NESRECOMP_RA_ROM");
    if (rom_path && rom_path[0]) rl_ra_load_game_file(rom_path);
}

static int get_text(void *context, const RecompRuntimeUiItem *item, char *out, size_t size)
{
    (void)context;
    if (!item || !out || !size) return 0;
    if (!strcmp(item->key, "ra.status")) snprintf(out, size, "%s", ra_status);
    else if (!strcmp(item->key, "ra.username")) snprintf(out, size, "%s", ra_username);
    /* Never display a committed password; its field is blank again after Enter. */
    else if (!strcmp(item->key, "ra.password")) out[0] = '\0';
    else if (!strcmp(item->key, "ra.list")) {
        if (rl_ra_status() == RL_RA_ACTIVE) {
            RaListCount count = {0, 0};
            rl_ra_list(ra_count_achievement, &count);
            snprintf(ra_list_summary, sizeof(ra_list_summary),
                     "%u / %u unlocked (casual)", count.unlocked, count.total);
        } else if (rl_ra_status() == RL_RA_NO_GAME) {
            snprintf(ra_list_summary, sizeof(ra_list_summary), "No set for this ROM.");
        }
        snprintf(out, size, "%s", ra_list_summary);
        return 1;
    } else return 0;
    return 1;
}

static int set_text(void *context, const RecompRuntimeUiItem *item, const char *value)
{
    (void)context;
    if (!item || !value) return 0;
    if (!strcmp(item->key, "ra.username")) snprintf(ra_username, sizeof(ra_username), "%s", value);
    else if (!strcmp(item->key, "ra.password")) snprintf(ra_password, sizeof(ra_password), "%s", value);
    else return 0;
    return 1;
}

static int run_action(void *context, const RecompRuntimeUiItem *item)
{
    (void)context;
    if (!item) return 0;
    ra_init();
    if (!strcmp(item->key, "ra.signin")) {
        if (!ra_username[0] || !ra_password[0]) {
            snprintf(ra_status, sizeof(ra_status), "Enter your username and password first.");
            return 1;
        }
        rl_ra_login(ra_username, ra_password);
        memset(ra_password, 0, sizeof(ra_password));
        snprintf(ra_status, sizeof(ra_status), "Signing in to RetroAchievements...");
    } else if (!strcmp(item->key, "ra.signout")) {
        rl_ra_logout();
        snprintf(ra_status, sizeof(ra_status), "Signed out of RetroAchievements.");
    } else return 0;
    return 1;
}

static int is_enabled(void *context, const RecompRuntimeUiItem *item)
{
    (void)context;
    if (!item) return 0;
    if (!strcmp(item->key, "ra.signin")) return ra_password[0] != '\0' && ra_username[0] != '\0';
    if (!strcmp(item->key, "ra.signout")) return rl_ra_status() != RL_RA_OFF && rl_ra_status() != RL_RA_SIGNED_OUT;
    return 1;
}

static void ra_ui_idle(void *context)
{
    time_t now = time(NULL);
    (void)context;
    /* The menu pauses emulation. Pump asynchronous sign-in / unlock responses while it is open. */
    if (now != ra_last_idle_second) {
        ra_last_idle_second = now;
        rl_ra_idle();
    }
}

static void achievements_power_on(void *context)
{
    (void)context;
    if (ra_initialized) rl_ra_reset();
    else ra_init();
}
static void achievements_frame_end(void *context) { (void)context; rl_ach_frame(); }

static int get_value(void *context, const RecompRuntimeUiItem *item, int *out)
{
    (void)context;
    if (item && !strcmp(item->key, "dk.arcade_audio") && out) {
        *out = arc_audio_off() ? 1 : 0;
        return 1;
    }
    if (!item || strcmp(item->key, "dk.monitor_format") || !out) return 0;
    /* Current NESRecomp exposes the aspect through cyc_video (the former
     * cyc_host_monitor_format helpers are gone). 0..3 = stock/16:9/21:9/32:9. */
    int mode = cyc_video_mode();
    *out = (mode >= 0 && mode <= 3) ? mode : 0;
    return 1;
}

static int set_value(void *context, const RecompRuntimeUiItem *item, int value)
{
    (void)context;
    if (item && !strcmp(item->key, "dk.arcade_audio")) {
        if (value < 0 || value > 1) return 0;
        arc_audio_set(value == 1);
        return 1;
    }
    if (!item || strcmp(item->key, "dk.monitor_format")) return 0;
    if (value < 0 || value > 3) return 0;
    cyc_video_set_mode(value);
    return 1;
}

static const RecompRuntimeUiCallbacks menu_callbacks = {
    .get_value = get_value,
    .set_value = set_value,
    .run_action = run_action,
    .is_enabled = is_enabled,
    .get_text = get_text,
    .set_text = set_text
};
#endif


/* ---- Arcade audio overlay -------------------------------------------------
 * Replaces the NES APU output with Donkey Kong arcade PCM samples (the arcade
 * board has no sound chip: i8035 + DAC). The NES APU is muted and arcade clips
 * are triggered from the game's own sound-RAM flags (Donkey-Kong-NES-
 * Disassembly / Data Crystal RAM map): $FC music, $FD fanfares, $FE sfx
 * (01=Fall,02=Spring,80=Hit), $FF sfx2 (01=Dead,04=Jump,08=Step), $06A3 current
 * music ($02=25M,$10=100M,$20=HurryUp,$40=Hammer). PCM: <exe>/arcade/*.pcm
 * (mono s16le 44100 Hz). */
#define ARC_MAX_VOICES 8
/* Per-voice gain in percent: loops/music sit lower than one-shots so that a
 * hammer theme plus an SFX does not slam into the limiter. 85% keeps the music
 * audible (0.6 was too quiet next to the one-shots) while headroom stays for
 * overlaps below the limiter knee. */
#define ARC_SFX_GAIN 100
#define ARC_LOOP_GAIN 85
/* Loop crossfade length in samples (~10 ms at 44100 Hz): the tail of a looping
 * clip is blended into its head at every wrap, so the loop seam does not click
 * (bacmusic is only ~1.16 s and wraps ~0.86 times per second). */
#define ARC_XFADE 441
typedef struct { int16_t *data; uint32_t frames; } ArcClip;
typedef struct { int clip; uint32_t pos; int loop; int active; int gain; } ArcVoice;

static ArcClip arc_clips[10];
static ArcVoice arc_voices[ARC_MAX_VOICES];
static int arc_loaded, arc_music_known, arc_flags_known;
static unsigned char arc_prev_fd, arc_prev_fe, arc_prev_ff, arc_prev_music, arc_prev_status;
static int arc_status_known;
/* Sticky latch for the transient walking bit ($FF&08): a set seen in any frame
 * counts as one step edge, even if the raw value drops back before the next
 * frame boundary. */
static int arc_walk_latch;

static const char *const arc_names[10] = {
    "walking", "jump", "jumpbar", "itemget", "death",
    "hammer", "howhigh", "intro1", "intro1_long", "bacmusic"
};

static void arc_load_clip(int i, const char *dir) {
    char path[1200];
    snprintf(path, sizeof path, "%s/%s.pcm", dir, arc_names[i]);
    FILE *f = fopen(path, "rb");
    if (!f) return;
    fseek(f, 0, SEEK_END); long n = ftell(f); fseek(f, 0, SEEK_SET);
    if (n <= 1) { fclose(f); return; }
    int16_t *buf = (int16_t *)malloc((size_t)n);
    if (!buf) { fclose(f); return; }
    if (fread(buf, 1, (size_t)n, f) != (size_t)n) { free(buf); fclose(f); return; }
    fclose(f);
    arc_clips[i].data = buf;
    arc_clips[i].frames = (uint32_t)(n / 2);
}

static void arcade_audio_init(void) {
    if (arc_loaded) return;
    arc_loaded = 1;
    char dir[1024] = "arcade", exe[1024];
    ssize_t n = readlink("/proc/self/exe", exe, sizeof exe - 1);
    if (n > 0) {
        exe[n] = 0;
        char *s = strrchr(exe, '/');
        if (s) { *s = 0; snprintf(dir, sizeof dir, "%s/arcade", exe); }
    }
    for (int i = 0; i < 10; i++) arc_load_clip(i, dir);
}

static void arc_play(int clip, int loop) {
    if (clip < 0 || clip >= 10 || !arc_clips[clip].data) return;
    if (loop) {
        for (int i = 0; i < ARC_MAX_VOICES; i++)
            if (arc_voices[i].active && arc_voices[i].clip == clip && arc_voices[i].loop) return;
    }
    for (int i = 0; i < ARC_MAX_VOICES; i++) {
        if (!arc_voices[i].active) {
            arc_voices[i].clip = clip; arc_voices[i].pos = 0;
            arc_voices[i].loop = loop; arc_voices[i].active = 1;
            arc_voices[i].gain = loop ? ARC_LOOP_GAIN : ARC_SFX_GAIN;
            return;
        }
    }
}

static void arc_stop_loop(int clip) {
    for (int i = 0; i < ARC_MAX_VOICES; i++)
        if (arc_voices[i].active && arc_voices[i].clip == clip && arc_voices[i].loop)
            arc_voices[i].active = 0;
}

/* Soft limiter instead of the old hard clamp: linear up to +/-27000, then a
 * tanh-like asymptote to +/-32767, so overlapping voices saturate gently
 * instead of clipping audibly. The knee was raised from 24000: with the music
 * at 85% a hammer theme plus a one-shot no longer gets squashed. */
static int32_t arc_soft_limit(int32_t x) {
    int32_t a = x >= 0 ? x : -x;
    if (a <= 27000) return x;
    int32_t over = a - 27000;
    int32_t lim = 27000 + (over * 5767) / (over + 5767);  /* -> 32767 asymptotically */
    return x > 0 ? lim : -lim;
}

static void arcade_audio_mix(void *ctx, int16_t *samples, size_t count) {
    (void)ctx;
    for (int i = 0; i < ARC_MAX_VOICES; i++) {
        ArcVoice *v = &arc_voices[i];
        if (!v->active) continue;
        ArcClip *c = &arc_clips[v->clip];
        uint32_t frames = c->frames;
        /* Loop crossfade: over the last F samples of a looping clip, blend the
         * tail out while the head fades in, so the wrap seam is continuous
         * (bacmusic is ~1.16 s and wraps ~0.86 times per second -> audible
         * click without this). The head samples consumed by the fade are
         * skipped after the wrap, so nothing is heard twice. */
        int F = v->loop && frames >= 2 ? (ARC_XFADE < (int)frames / 2 ? ARC_XFADE : (int)frames / 2) : 0;
        for (size_t k = 0; k < count; k++) {
            int32_t val;
            if (F && v->pos + (uint32_t)F >= frames) {
                int j = (int)(v->pos - (frames - (uint32_t)F));   /* 0 .. F-1 */
                int32_t old = c->data[v->pos];
                int32_t head = c->data[j];
                val = (int32_t)((old * (F - 1 - j) + head * j) / (F - 1)) * v->gain / 100;
            } else {
                val = (int32_t)((int32_t)c->data[v->pos] * v->gain / 100);
            }
            int32_t s = (int32_t)samples[k] + val;
            samples[k] = (int16_t)arc_soft_limit(s);
            if (++v->pos >= frames) {
                if (v->loop) v->pos = (uint32_t)F;           /* head already consumed by the fade */
                else { v->active = 0; break; }
            }
        }
    }
}

static int arc_disabled = -1;

static int arc_audio_off(void) {
    if (arc_disabled < 0) arc_disabled = getenv("DK_NO_ARCADE") != NULL;
    return arc_disabled;
}

static void arc_stop_all(void) {
    for (int i = 0; i < ARC_MAX_VOICES; i++) arc_voices[i].active = 0;
}

/* Menu row: switch between the arcade overlay and the original NES audio. */
static void arc_audio_set(int off) {
    arc_disabled = off ? 1 : 0;
    if (off) {
        arc_stop_all();
        cyc_mod_set_apu_audio_mute(0);
    } else {
        arc_flags_known = 0; arc_status_known = 0; arc_music_known = 0;
        cyc_mod_set_apu_audio_mute(0x1F);
    }
}

static void arcade_load_setting(void *ctx, const char *key, const char *value) {
    (void)ctx;
    if (key && value && !strcmp(key, "ArcadeAudio")) arc_disabled = atoi(value) ? 0 : 1;
}

static void arcade_save_settings(void *ctx, FILE *f) {
    (void)ctx;
    if (f) fprintf(f, "ArcadeAudio = %d\n", arc_audio_off() ? 0 : 1);
}

static void arcade_audio_frame(void *ctx) {
    (void)ctx;
    if (arc_audio_off()) { cyc_mod_set_apu_audio_mute(0); return; }  /* NES audio */
    cyc_mod_set_apu_audio_mute(0x1F);   /* silence the NES APU; arcade overlay speaks */
    arcade_audio_init();
    const uint8_t *ram = cyc_cpu_ram();
    if (!ram) return;

    unsigned char fd = ram[0xFD], fe = ram[0xFE], ff = ram[0xFF], cur = ram[0x06A3];
    unsigned char fd_new = 0, fe_new = 0, ff_new = 0;
    if (!arc_flags_known) {
        /* Power-on RAM is garbage (0x0F/0xF0): take it as the starting state
         * instead of reading a rock-solid "rising edge" from it. */
        arc_flags_known = 1;
        arc_prev_fd = fd; arc_prev_fe = fe; arc_prev_ff = ff;
    } else {
        fd_new = fd & (unsigned char)~arc_prev_fd;
        fe_new = fe & (unsigned char)~arc_prev_fe;
        ff_new = ff & (unsigned char)~arc_prev_ff;
        /* Sticky walking: $FF&08 is transient; latch any set seen and consume
         * it, so no step is lost even if the bit drops before the next frame. */
        if (ff & 0x08) arc_walk_latch = 1;
        if (arc_walk_latch) { arc_play(0, 0); arc_walk_latch = 0; }
    }

    unsigned char st = ram[0x96];
    if (!arc_status_known) { arc_status_known = 1; arc_prev_status = st; }
    else if (st != arc_prev_status) {
        if (st == 0x04) arc_play(1, 0);        /* status 04: jump */
        else if (st == 0xFF) {                  /* status FF: dead -> stop loops + death */
            arc_stop_loop(5); arc_stop_loop(9);
            arc_play(4, 0);
        }
        arc_prev_status = st;
    }
    /* Death also stops the loops via the persistent $96==0xFF / $FF&01 edge. */
    if (st == 0xFF || (ff_new & 0x01)) { arc_stop_loop(5); arc_stop_loop(9); }

    if (fd_new & 0x01) arc_play(7, 0);   /* fanfare game start -> intro1 */
    if (fd_new & 0x08) {                  /* phase change: stop loops + fanfare */
        arc_stop_loop(5); arc_stop_loop(9);
        arc_play(6, 0);
    }
    if (fd_new & 0x20) arc_play(3, 0);   /* fanfare score/item  -> itemget */
    if (ff_new & 0x04) arc_play(1, 0);   /* sfx2 jump           -> jump */
    if (fe_new & 0x80) arc_play(2, 0);   /* sfx hit             -> jumpbar */
    if (fe_new & 0x01) arc_play(2, 0);   /* sfx fall            -> jumpbar */

    if (!arc_music_known || cur != arc_prev_music) {
        arc_music_known = 1;
        arc_prev_music = cur;
        arc_stop_loop(5);  /* hammer */
        arc_stop_loop(9);  /* bgm */
        if (cur == 0x40) arc_play(5, 1);              /* hammer theme */
        else if (cur == 0x02 || cur == 0x10) arc_play(9, 1); /* 25M/100M bgm */
        else if (cur == 0x20) arc_play(9, 1);         /* hurry-up bgm */
    }

    arc_prev_fd = fd; arc_prev_fe = fe; arc_prev_ff = ff;
}

#ifdef CYC_WITH_RECOMP_UI
static const CycHostExtras extras = {
    .menu_items = menu_items,
    .menu_item_count = sizeof(menu_items) / sizeof(menu_items[0]),
    .menu_callbacks = &menu_callbacks,
    .power_on = achievements_power_on,
    .frame_begin = arcade_audio_frame,
    .frame_end = achievements_frame_end,
    .ui_render = ra_ui_idle,
    .audio_rate = 44100,
    .audio_mix = arcade_audio_mix,
    .load_setting = arcade_load_setting,
    .save_settings = arcade_save_settings
};
#else
static const CycHostExtras extras = {
    .frame_begin = arcade_audio_frame,
    .audio_rate = 44100,
    .audio_mix = arcade_audio_mix,
    .load_setting = arcade_load_setting,
    .save_settings = arcade_save_settings
};
#endif

const CycHostExtras *cyc_host_extras(void) { return &extras; }
