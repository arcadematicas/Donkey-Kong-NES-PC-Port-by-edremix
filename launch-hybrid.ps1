param(
    [ValidateSet('normal', 'original-edition')]
    [string]$Version
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$root = $PSScriptRoot
$exe = Join-Path $root 'build\windowed\Release\donkey_kong_hybrid_display-options.exe'
$normalRom = Join-Path $root 'build\input\Donkey-Kong-World-Rev1.nes'
$originalEditionRom = Join-Path (Split-Path $root -Parent) 'roms\dkoe.nes'

if (-not $Version) {
    Write-Host 'Donkey Kong NES Hybrid Recomp'
    Write-Host '1) NES World Rev 1'
    Write-Host '2) Original Edition (unpatched; no high-score saving patch)'
    $selection = Read-Host 'Choose version (1/2)'
    $Version = if ($selection -eq '2') { 'original-edition' } else { 'normal' }
}

if (-not (Test-Path -LiteralPath $exe)) {
    throw "Windowed runner not found: $exe. Build it first with .\build-hybrid.ps1 -Windowed -BuildDirectory .\build\windowed"
}

$rom = if ($Version -eq 'original-edition') { $originalEditionRom } else { $normalRom }
if (-not (Test-Path -LiteralPath $rom)) {
    throw "Required local ROM was not found: $rom. Prepare the supplied ROM inputs with .\build-variants.ps1 first."
}

Start-Process -FilePath $exe -ArgumentList @('"' + $rom + '"') -WorkingDirectory $root
