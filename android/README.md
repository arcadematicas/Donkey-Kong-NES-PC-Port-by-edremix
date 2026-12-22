# Android build and release signing

The Android app module builds ARM64 with SDL2's Android activity. Its Android document picker copies the player's selected `.nes` into app-owned storage before handing it to the native launcher. The SDL2 source archive is downloaded during the Gradle build and checked against a pinned SHA-256 digest.

Local Android builds also need both supported ROMs because NESRecomp generates native game code from those local images. No ROM is added to the repository. The v1.1.0 APK is a device-test build signed with the local Android debug key, not a production release signature.

## Build a debug APK

Install JDK 17, Android SDK Platform 35, Build Tools 35, NDK 28.2.13676358 and CMake 3.31.6. Set `JAVA_HOME`, `ANDROID_HOME` and `ANDROID_USER_HOME`, then run:

```powershell
./android/gradlew.bat -p android assembleDebug
```

The debug APK is written to `android/app/build/outputs/apk/debug/`. The v1.1.0 debug APK has been installed on an Android device. Do not replace it with an APK signed by a different key without uninstalling it first. A production APK needs a persistent release signature.

## Create and use a release key

The release key is a permanent project credential. Android only accepts an update when it is signed with the same key as the installed APK. Do not regenerate it after publishing the first Android release.

## Create the key once

Install a JDK (Android Studio includes one), then run this from PowerShell:

```powershell
./android/create-release-keystore.ps1
```

The script writes the keystore to `%USERPROFILE%\.android\keystores\donkey-kong-nes-release.jks`. `keytool` asks for the passwords interactively; the script does not put them in command arguments or project files. Back up the keystore and passwords securely. Never commit them or attach them to a public release.

For `assembleRelease`, set these process environment variables locally before running Gradle:

```powershell
$env:ANDROID_RELEASE_KEYSTORE = "$env:USERPROFILE\.android\keystores\donkey-kong-nes-release.jks"
$env:ANDROID_RELEASE_KEY_ALIAS = 'donkey-kong-nes-release'
$env:ANDROID_RELEASE_STORE_PASSWORD = '<your store password>'
$env:ANDROID_RELEASE_KEY_PASSWORD = '<your key password>'
./android/gradlew.bat -p android assembleRelease
```

Keep the passwords in a private password manager. Do not save them in project files, shell profiles or GitHub unless a later CI signing setup is explicitly chosen. Do not upload a production APK to RecompLauncher until a permanent release key has been created, backed up securely, and used to install and check that build on a device.
