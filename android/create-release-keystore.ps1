param(
    [string] $Keytool = ""
)

$ErrorActionPreference = "Stop"

if (-not $Keytool) {
    $resolved = Get-Command keytool -ErrorAction SilentlyContinue
    if ($resolved) {
        $Keytool = $resolved.Source
    } elseif ($env:JAVA_HOME) {
        $candidate = Join-Path $env:JAVA_HOME "bin\keytool.exe"
        if (Test-Path -LiteralPath $candidate) { $Keytool = $candidate }
    }
}

if (-not $Keytool -or -not (Test-Path -LiteralPath $Keytool)) {
    throw "keytool was not found. Install a JDK (Android Studio includes one), then rerun this script or pass -Keytool with the full path to keytool.exe."
}

$keyDirectory = Join-Path $env:USERPROFILE ".android\keystores"
$keystore = Join-Path $keyDirectory "donkey-kong-nes-release.jks"
New-Item -ItemType Directory -Path $keyDirectory -Force | Out-Null

if (Test-Path -LiteralPath $keystore) {
    throw "A keystore already exists at $keystore. The script will not replace it; keep using the existing release key for every update."
}

Write-Host "Creating the permanent Donkey Kong NES Android release key."
Write-Host "Key file: $keystore"
Write-Host "keytool will ask for passwords and certificate details interactively. Do not lose the passwords."
& $Keytool -genkeypair -v -keystore $keystore -alias donkey-kong-nes-release -keyalg RSA -keysize 3072 -validity 10000
if ($LASTEXITCODE -ne 0) {
    if (Test-Path -LiteralPath $keystore) { Remove-Item -LiteralPath $keystore -Force }
    throw "keytool failed to create the release key."
}

Write-Host ""
Write-Host "Created $keystore"
Write-Host "Back it up securely in at least two places. Never commit or upload the keystore or its passwords."
