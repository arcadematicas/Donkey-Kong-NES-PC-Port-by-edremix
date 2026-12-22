param(
    [string]$BuildOutput = (Join-Path $PSScriptRoot '..\build\windowed-achievements\Release'),
    [string]$OutputDirectory = (Join-Path $PSScriptRoot '..\release\local')
)
$ErrorActionPreference = 'Stop'
$projectRoot = (Resolve-Path (Join-Path $PSScriptRoot '..')).Path
$buildOutput = (Resolve-Path $BuildOutput).Path
$outputDirectory = [IO.Path]::GetFullPath($OutputDirectory)
$stage = Join-Path $outputDirectory 'stage'
$free = Join-Path $stage 'free'
$bundled = Join-Path $stage 'bundled'
$appFiles = @('concrt140.dll','msvcp140.dll','msvcp140_1.dll','msvcp140_2.dll','msvcp140_atomic_wait.dll','msvcp140_codecvt_ids.dll','vcruntime140.dll','vcruntime140_1.dll','SDL2.dll')
$exe = Join-Path $buildOutput 'DonkeyKongNES.exe'
if (-not (Test-Path -LiteralPath $exe)) { $exe = Join-Path $buildOutput 'donkey_kong_hybrid_display-options.exe' }
if (-not (Test-Path -LiteralPath $exe)) { throw "Game executable not found under $buildOutput" }
$roms = (Resolve-Path (Join-Path $projectRoot '..\roms')).Path
$normalRom = Join-Path $projectRoot 'build\input\Donkey-Kong-World-Rev1.nes'
$oeRom = Join-Path $roms 'dkoe.nes'
foreach ($p in @($normalRom,$oeRom)) { if (-not (Test-Path -LiteralPath $p)) { throw "Missing local ROM required for the bundled installer: $p" } }

if (Test-Path -LiteralPath $stage) { Remove-Item -LiteralPath $stage -Recurse -Force }
New-Item -ItemType Directory -Path $free,$bundled,$outputDirectory -Force | Out-Null
foreach ($variant in @(@{Root=$free; Bundle=$false},@{Root=$bundled; Bundle=$true})) {
    $payload = Join-Path $variant.Root 'payload'
    New-Item -ItemType Directory -Path $payload -Force | Out-Null
    Copy-Item -LiteralPath $exe -Destination (Join-Path $payload 'DonkeyKongNES.exe')
    foreach ($dll in $appFiles) {
        $source = Join-Path $buildOutput $dll
        if (Test-Path -LiteralPath $source) { Copy-Item -LiteralPath $source -Destination $payload }
    }
    Copy-Item -LiteralPath (Join-Path $buildOutput 'assets') -Destination $payload -Recurse
    if ($variant.Bundle) {
        New-Item -ItemType Directory -Path (Join-Path $payload 'roms') -Force | Out-Null
        Copy-Item -LiteralPath $normalRom -Destination (Join-Path $payload 'roms\World-Rev-1.nes')
        Copy-Item -LiteralPath $oeRom -Destination (Join-Path $payload 'roms\Original-Edition.nes')
    }
    if (-not $variant.Bundle -and (Get-ChildItem -LiteralPath $payload -Recurse -Filter '*.nes' | Measure-Object).Count -gt 0) {
        throw 'ROM-free package staging unexpectedly contains an NES ROM.'
    }
    Compress-Archive -Path (Join-Path $payload '*') -DestinationPath (Join-Path $variant.Root 'payload.zip') -CompressionLevel Optimal
}

$compiler = Join-Path $env:WINDIR 'Microsoft.NET\Framework64\v4.0.30319\csc.exe'
if (-not (Test-Path -LiteralPath $compiler)) { throw 'The .NET Framework C# compiler was not found.' }
foreach ($spec in @(
    @{Name='DonkeyKongNES-ROMFree-Setup'; Mode='free'; Root=$free},
    @{Name='DonkeyKongNES-WithROM-Local-Setup'; Mode='bundled'; Root=$bundled}
)) {
    $exeOut = Join-Path $outputDirectory ($spec.Name + '.exe')
    $args = @(
        '/nologo','/target:winexe','/platform:anycpu',
        '/reference:System.Windows.Forms.dll','/reference:System.IO.Compression.dll',
        '/reference:System.IO.Compression.FileSystem.dll','/reference:Microsoft.CSharp.dll',
        "/resource:$(Join-Path $spec.Root 'payload.zip'),payload.zip",
        "/win32icon:$(Join-Path $projectRoot 'assets\windows\donkey-kong-nes.ico')"
    )
    if ($spec.Mode -eq 'bundled') { $args += '/define:BUNDLED' }
    $args += @("/out:$exeOut",(Join-Path $PSScriptRoot 'Installer.cs'))
    & $compiler @args
    if ($LASTEXITCODE -ne 0 -or -not (Test-Path -LiteralPath $exeOut)) { throw "Installer compilation failed for $exeOut (exit $LASTEXITCODE)" }
}
$publicDirectory = Join-Path $projectRoot 'release\public'
New-Item -ItemType Directory -Path $publicDirectory -Force | Out-Null
$publicInstaller = Join-Path $publicDirectory 'DonkeyKongNES-ROMFree-Setup.exe'
Copy-Item -LiteralPath (Join-Path $outputDirectory 'DonkeyKongNES-ROMFree-Setup.exe') -Destination $publicInstaller -Force
Write-Host "Created ROM-free installer: $publicInstaller"
Write-Host "Created local-only ROM installer: $(Join-Path $outputDirectory 'DonkeyKongNES-WithROM-Local-Setup.exe')"
