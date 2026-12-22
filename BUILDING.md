# Building from source (Windows)

## Prerequisites

- Windows 10 or later, Git, CMake 3.20+, and Visual Studio Build Tools with the C/C++ workload and Windows SDK.
- The NESRecomp source and its recursive submodules, the matching `recomp-ui` checkout, and the RecompAchievements SDK.
- Both supported, unmodified NES ROM files supplied locally. The standard image is `build/input/Donkey-Kong-World-Rev1.nes`; the unpatched Original Edition image is `../roms/dkoe.nes`.

ROM images and compiled output are excluded from Git. Do not commit or upload ROMs. The save-patched Original Edition is not supported by this build.

## Prepare dependencies and ROMs

From the project directory, create the dependency folders and clone the upstream projects:

```powershell
New-Item -ItemType Directory -Force tools\source-checkout | Out-Null
git clone --recurse-submodules https://github.com/mstan/nesrecomp.git tools\source-checkout\nesrecomp-master
git clone https://github.com/mstan/recomp-ui.git tools\recomp-ui
git clone https://github.com/elripalda/RecompAchievements.git tools\recomp-achievements
git -C tools\recomp-achievements checkout 3b95f14
```

The RecompAchievements SDK revision used for this integration is `3b95f14`. Its RetroAchievements module is built in; sign-in and the original Donkey Kong NES set are available from the in-game **Achievements** settings section. RetroAchievements is casual-only, and the selected ROM file is fingerprinted locally by the SDK.

Place your local World Rev 1 image at `build/input/Donkey-Kong-World-Rev1.nes` and your unpatched Original Edition image at `../roms/dkoe.nes`. Run:

```powershell
Set-ExecutionPolicy -Scope Process Bypass
./build-hybrid.ps1 -Windowed -BuildDirectory ./build/windowed
```

`build-hybrid.ps1` applies the small branding patch to the NESRecomp launcher source before configuration. The resulting executable is placed in the selected build folder's `Release` directory.

The upstream projects and their submodules have their own licenses. Review those terms before redistributing binaries or source.
