# Game setup

## Display

- **Game aspect:** Original (NES pixel shape), 4:3, or 16:9 stretched.
- **Monitor format:** 4:3, 16:9, 21:9, or 32:9. This setting controls the window/fullscreen canvas. When the game image is narrower, the included NES cartridge bezel fills the remaining space.
- **Scaling filter:** Nearest preserves hard pixel edges; Linear smooths scaling; Sharp Fractional provides a sharper fractional scale.
- **Shaders:** CRT Scanlines, Phosphor RGB, and Composite Soft are optional display effects. They do not add high-resolution artwork.

## Controls

Open the launcher’s **Input** settings to bind keyboard and controller buttons. The NES D-pad controls movement; the two NES action buttons are mapped to the configured game buttons. The launcher can detect connected SDL-compatible gamepads.

Hold **F8** (or the configured rewind shortcut) to rewind. Releasing it resumes play from the displayed moment. Press **F7** to open save states; use the arrow keys to select a slot, **S** to save, and **Enter** to load. Rewind and save-state shortcuts can be changed in the launcher’s input settings.

## Versions

- **Donkey Kong (World) Rev 1:** the standard NES release.
- **Donkey Kong Original Edition:** the expanded NES release with the additional 50 m stage. Use the unpatched image. The top-score save patch is not included because it changes the mapper and caused corrupted graphics in this recomp build.

The launcher verifies the selected ROM identity. Use a matching supported image; renamed or modified images may be rejected.

## RetroAchievements

Open the in-game menu and select **Achievements**. Enter your RetroAchievements username and password, submit the password field, then choose **Sign In**. The password is cleared immediately after it is submitted and is not saved. A sign-in token is stored under RecompLauncher's managed game data directory. The original achievement set and unlocks come from RetroAchievements and run in casual mode; this recomp does not redistribute achievement data or ROM files.
