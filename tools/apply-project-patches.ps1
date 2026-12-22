param([Parameter(Mandatory=$true)][string]$EngineRoot)
$ErrorActionPreference = 'Stop'
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)
$file = Join-Path $EngineRoot 'runner\cyc\cyc_ui_launcher.c'
if (-not (Test-Path -LiteralPath $file)) { throw "NESRecomp launcher source not found: $file" }
$text = Get-Content -LiteralPath $file -Raw
$branding = 'snprintf(name, sizeof(name), "%s", "Donkey Kong Arcade NES PC-Port by edremix");'
if ($text.Contains($branding)) {
    Write-Host 'Project launcher branding is already applied.'
} else {
    $pattern = '(?s)    if \(cyc_native_display_name\) snprintf\(name, sizeof\(name\), "%s", cyc_native_display_name\);\r?\n    else if \(cyc_native_program_name\) snprintf\(name, sizeof\(name\), "%s", cyc_native_program_name\);\r?\n    else stem_of\(\*rom_path \? \*rom_path : "NES", name, sizeof\(name\)\);'
    if (-not [regex]::IsMatch($text, $pattern)) { throw 'Launcher source differs from the expected upstream version; branding patch was not applied.' }
    $text = [regex]::Replace($text, $pattern, "    $branding", 1)
    [IO.File]::WriteAllText($file, $text, $utf8NoBom)
    Write-Host 'Applied launcher branding: Donkey Kong Arcade NES PC-Port by edremix'
}

# RecompLauncher passes its managed data directory as --config. Keep save states
# beside that config file so settings, battery saves and rewind states all live
# under {data}; ordinary launches still resolve beside the executable.
$sdlFile = Join-Path $EngineRoot 'runner\cyc\cyc_sdl.c'
if (-not (Test-Path -LiteralPath $sdlFile)) { throw "NESRecomp SDL host source not found: $sdlFile" }
$sdl = Get-Content -LiteralPath $sdlFile -Raw
$old = '    snprintf(out, n, "%s", cyc_settings_default_path());'
$new = '    snprintf(out, n, "%s", s_set_path[0] ? s_set_path : cyc_settings_default_path());'
if (-not $sdl.Contains($new)) {
    if (-not $sdl.Contains($old)) { throw 'SDL host path helper differs from the expected upstream version; data-path patch was not applied.' }
    $sdl = $sdl.Replace($old, $new)
    [IO.File]::WriteAllText($sdlFile, $sdl, $utf8NoBom)
    Write-Host 'Applied launcher data-path support for save states.'
} else {
    Write-Host 'Launcher data-path support is already applied.'
}
$oldComment = '/* <exe dir>/<name>: the directory config.ini is in. */'
$newComment = '/* <settings dir>/<name>: the directory config.ini is in. */'
if ($sdl.Contains($oldComment)) {
    $sdl = $sdl.Replace($oldComment, $newComment)
    [IO.File]::WriteAllText($sdlFile, $sdl, $utf8NoBom)
}

# Android packages load native code from the read-only APK/system area. Keep
# the editable mod catalog under SDL's app-private writable preferences path.
$oldModsRoot = '    } else exe_path(mods, sizeof(mods), "mods");'
$newModsRoot = @'
    } else {
#ifdef __ANDROID__
        /* Android's APK/native library directory is read-only. Keep the mod
         * catalog in SDL's per-application writable preferences directory. */
        char *pref = SDL_GetPrefPath("edremix", "DonkeyKongNES");
        if (!pref || snprintf(mods, sizeof mods, "%smods", pref) >= (int)sizeof mods) {
            if (pref) SDL_free(pref);
            fprintf(stderr, "Cannot create the Android mod data directory\n");
            return 2;
        }
        SDL_free(pref);
#else
        exe_path(mods, sizeof(mods), "mods");
#endif
    }
'@.TrimEnd()
if (-not $sdl.Contains($newModsRoot)) {
    if (-not $sdl.Contains($oldModsRoot)) { throw 'Mods catalog path differs from the expected upstream version; Android data-path patch was not applied.' }
    $sdl = $sdl.Replace($oldModsRoot, $newModsRoot)
    [IO.File]::WriteAllText($sdlFile, $sdl, $utf8NoBom)
    Write-Host 'Applied Android writable mod-catalog path.'
}

# Android uses SDLActivity, which loads libmain.so and looks up SDL_main.
$launcherFile = Join-Path $EngineRoot 'runner\cyc\cyc_ui_launcher.c'
$launcher = Get-Content -LiteralPath $launcherFile -Raw
$oldBase = '    char *base = SDL_GetBasePath();'
$newBase = @'
#ifdef __ANDROID__
    /* SDL_GetBasePath is unsupported on Android. Use SDL's app-private files
     * directory so the launcher can find the staged fonts and images. */
    char *base = SDL_GetPrefPath("edremix", "DonkeyKongNES");
#else
    char *base = SDL_GetBasePath();
#endif
'@.TrimEnd()
if (-not $launcher.Contains($newBase)) {
    if (-not $launcher.Contains($oldBase)) { throw 'Launcher base-path code differs from the expected upstream version; Android assets-path patch was not applied.' }
    $launcher = $launcher.Replace($oldBase, $newBase)
    [IO.File]::WriteAllText($launcherFile, $launcher, $utf8NoBom)
    Write-Host 'Applied Android launcher assets base path.'
}

# SDL_GetBasePath is unsupported on Android; storing config.ini beside that
# nonexistent executable path made every launcher setting appear temporary.
$settingsFile = Join-Path $EngineRoot 'runner\cyc\cyc_settings.c'
$settings = Get-Content -LiteralPath $settingsFile -Raw
$newPlatformBranch = @'
#elif defined(__ANDROID__)
    char *pref = SDL_GetPrefPath("edremix", "DonkeyKongNES");
    if (pref) {
        snprintf(path, sizeof(path), "%sconfig.ini", pref);
        SDL_free(pref);
    } else {
        snprintf(path, sizeof(path), "config.ini");
    }
    return path;
#elif defined(__APPLE__)
'@.TrimEnd()
if (-not $settings.Contains('const char *cyc_settings_default_path(void)')) {
    throw 'Settings default path function was not found; Android persistence patch was not applied.'
}
$settingsFunctionStart = $settings.IndexOf('const char *cyc_settings_default_path(void)')
$settingsPrefix = $settings.Substring(0, $settingsFunctionStart)
$settingsBody = $settings.Substring($settingsFunctionStart)
# Repair older attempts which accidentally inserted executable statements in
# the platform-header include block. Restrict changes to text before the path function.
$settingsPrefix = [regex]::Replace($settingsPrefix, '(?s)#elif defined\(__ANDROID__\)\s+char \*pref = SDL_GetPrefPath\("edremix", "DonkeyKongNES"\);.*?return path;\s+#elif defined\(__APPLE__\)', '#elif defined(__APPLE__)', 1)
if (-not $settingsBody.Contains($newPlatformBranch)) {
    $appleBranchAt = $settingsBody.IndexOf('#elif defined(__APPLE__)')
    if ($appleBranchAt -lt 0) {
        throw 'Settings default path differs from the expected upstream version; Android persistence patch was not applied.'
    }
    $settingsBody = $settingsBody.Remove($appleBranchAt, '#elif defined(__APPLE__)'.Length).Insert($appleBranchAt, $newPlatformBranch)
}
if (-not $settingsPrefix.Contains('#include <SDL.h>')) {
    $settingsPrefix = $settingsPrefix.Replace('#include "cyc_settings.h"', '#include "cyc_settings.h"' + "`r`n" + '#ifdef __ANDROID__' + "`r`n" + '#include <SDL.h>' + "`r`n" + '#endif')
}
$settings = $settingsPrefix + $settingsBody
if (-not (Get-Content -LiteralPath $settingsFile -Raw).Equals($settings)) {
    [IO.File]::WriteAllText($settingsFile, $settings, $utf8NoBom)
    Write-Host 'Applied Android persistent settings path.'
}

# Reuse the Windows NES bezel on Android from the same private asset directory.
$oldBezelBase = "    if (!s_arcade_bezel) {`r`n        char *base = SDL_GetBasePath();"
$newBezelBase = @'
    if (!s_arcade_bezel) {
#ifdef __ANDROID__
        char *base = SDL_GetPrefPath("edremix", "DonkeyKongNES");
#else
        char *base = SDL_GetBasePath();
#endif
'@.TrimEnd()
if (-not $sdl.Contains($newBezelBase)) {
    $oldBezelBaseLf = "    if (!s_arcade_bezel) {`n        char *base = SDL_GetBasePath();"
    if ($sdl.Contains($oldBezelBase)) { $sdl = $sdl.Replace($oldBezelBase, $newBezelBase) }
    elseif ($sdl.Contains($oldBezelBaseLf)) { $sdl = $sdl.Replace($oldBezelBaseLf, $newBezelBase) }
    else { throw 'Bezel loading differs from the expected upstream version; Android overlay patch was not applied.' }
    [IO.File]::WriteAllText($sdlFile, $sdl, $utf8NoBom)
    Write-Host 'Applied Android bezel asset path.'
}

# NESRecomp normally emits a desktop executable named after the game.
$projectFile = Join-Path $EngineRoot 'runner\cyc\project.cmake'
if (-not (Test-Path -LiteralPath $projectFile)) { throw "NESRecomp CMake project file not found: $projectFile" }
$project = Get-Content -LiteralPath $projectFile -Raw
$oldTarget = '    add_executable(${target} ${NESRECOMP_CYC_SOURCES} ${_nes_program_sources})'
$newTarget = @'
    if(ANDROID)
        add_library(${target} SHARED ${NESRECOMP_CYC_SOURCES} ${_nes_program_sources})
        target_compile_definitions(${target} PRIVATE "main=SDL_main")
        set_target_properties(${target} PROPERTIES OUTPUT_NAME "main")
    else()
        add_executable(${target} ${NESRECOMP_CYC_SOURCES} ${_nes_program_sources})
    endif()
'@.TrimEnd()
if (-not $project.Contains($newTarget)) {
    if (-not $project.Contains($oldTarget)) { throw 'NESRecomp target declaration differs from the expected upstream version; Android shared-library patch was not applied.' }
    $project = $project.Replace($oldTarget, $newTarget)
    [IO.File]::WriteAllText($projectFile, $project, $utf8NoBom)
    Write-Host 'Applied Android SDL shared-library target support.'
}
$cycFile = Join-Path $EngineRoot 'runner\cyc\cyc.cmake'
$cyc = Get-Content -LiteralPath $cycFile -Raw
$oldSdl = '    find_package(SDL2 CONFIG QUIET)' + "`r`n" + '    if(NOT SDL2_FOUND)'
$newSdl = @'
    if(ANDROID AND TARGET SDL2::SDL2)
        set(SDL2_FOUND TRUE)
    else()
        find_package(SDL2 CONFIG QUIET)
    endif()
    if(NOT SDL2_FOUND)
'@.TrimEnd()
if (-not $cyc.Contains($newSdl)) {
    if (-not $cyc.Contains($oldSdl)) {
        $oldSdl = '    find_package(SDL2 CONFIG QUIET)' + "`n" + '    if(NOT SDL2_FOUND)'
    }
    if (-not $cyc.Contains($oldSdl)) { throw 'NESRecomp SDL discovery differs from the expected upstream version; Android SDL patch was not applied.' }
    $cyc = $cyc.Replace($oldSdl, $newSdl)
    [IO.File]::WriteAllText($cycFile, $cyc, $utf8NoBom)
    Write-Host 'Applied Android SDL source target discovery.'
}
$oldStatePath = @'
    char dir[1100];
    char *base_path = SDL_GetBasePath();
    if (base_path) { snprintf(dir, sizeof(dir), "%ssaves", base_path); SDL_free(base_path); }
    else exe_path(dir, sizeof(dir), "saves");
'@
$newStatePath = @'
    char dir[1100];
    exe_path(dir, sizeof(dir), "saves");
'@
if (-not $sdl.Contains($newStatePath)) {
    if (-not $sdl.Contains($oldStatePath)) { throw 'Save-state directory differs from the expected upstream version; data-path patch was not applied.' }
    $sdl = $sdl.Replace($oldStatePath, $newStatePath)
    [IO.File]::WriteAllText($sdlFile, $sdl, $utf8NoBom)
    Write-Host 'Save-state files now follow the selected config directory.'
}
