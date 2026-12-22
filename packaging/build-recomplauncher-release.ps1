param(
    [Parameter(Mandatory = $true)]
    [ValidatePattern('^[0-9]+\.[0-9]+\.[0-9]+([-.][0-9A-Za-z.-]+)?$')]
    [string]$Version,
    [string]$BuildOutput,
    [string]$OutputDirectory
)

$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
if (-not $BuildOutput) { $BuildOutput = Join-Path $projectRoot 'build\windowed-achievements\Release' }
if (-not $OutputDirectory) { $OutputDirectory = Join-Path $projectRoot 'release\public' }
$buildOutput = (Resolve-Path $BuildOutput).Path
$outputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
$exe = Join-Path $buildOutput 'DonkeyKongNES.exe'
$manifest = Join-Path $projectRoot 'recomplauncher.json'
$achievementsLicense = Join-Path $projectRoot 'tools\recomp-achievements\LICENSE'
$dlls = @(
    'concrt140.dll', 'msvcp140.dll', 'msvcp140_1.dll', 'msvcp140_2.dll',
    'msvcp140_atomic_wait.dll', 'msvcp140_codecvt_ids.dll',
    'vcruntime140.dll', 'vcruntime140_1.dll', 'SDL2.dll'
)

if (-not (Test-Path -LiteralPath $exe)) { throw "Game executable not found: $exe" }
if (-not (Test-Path -LiteralPath $manifest)) { throw "RecompLauncher manifest not found: $manifest" }
if (-not (Test-Path -LiteralPath (Join-Path $buildOutput 'assets'))) { throw 'Build assets directory not found.' }
New-Item -ItemType Directory -Path $outputDirectory -Force | Out-Null
$outputDirectory = (Resolve-Path $outputDirectory).Path
$stage = Join-Path $outputDirectory ('.recomplauncher-stage-' + [guid]::NewGuid().ToString('N'))
$payload = Join-Path $stage "DonkeyKongNES-v$Version"
$archive = Join-Path $outputDirectory "DonkeyKongNES-v$Version-Windows-x64.zip"

try {
    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    Copy-Item -LiteralPath $exe -Destination (Join-Path $payload 'DonkeyKongNES.exe')
    foreach ($dll in $dlls) {
        $source = Join-Path $buildOutput $dll
        if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $payload }
    }
    Copy-Item -LiteralPath (Join-Path $buildOutput 'assets') -Destination $payload -Recurse
    Copy-Item -LiteralPath $manifest -Destination $payload
    if (-not (Test-Path -LiteralPath $achievementsLicense)) { throw "RecompAchievements license not found: $achievementsLicense" }
    Copy-Item -LiteralPath $achievementsLicense -Destination (Join-Path $payload 'RecompAchievements-LICENSE.txt')

    $romFiles = @(Get-ChildItem -LiteralPath $payload -Recurse -File -Filter '*.nes')
    if ($romFiles.Count -gt 0) { throw 'The RecompLauncher archive staging unexpectedly contains a ROM.' }
    if (-not (Test-Path -LiteralPath (Join-Path $payload 'recomplauncher.json'))) {
        throw 'recomplauncher.json is missing from the archive root.'
    }

    if (Test-Path -LiteralPath $archive) { Remove-Item -LiteralPath $archive -Force }
    Compress-Archive -Path (Join-Path $payload '*') -DestinationPath $archive -CompressionLevel Optimal
    Write-Host "Created ROM-free RecompLauncher release: $archive"
} finally {
    if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
}
