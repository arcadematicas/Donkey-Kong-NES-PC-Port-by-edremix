param(
    [string]$RecompExe = (Join-Path $PSScriptRoot 'tools\nesrecomp.exe')
)

$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$romDir = Join-Path $PSScriptRoot '..\roms'
$buildDir = Join-Path $PSScriptRoot 'build'
$normalZip = Join-Path $romDir 'Donkey Kong (World) (Rev 1).zip'
$originalEdition = Join-Path $romDir 'dkoe.nes'
$normalInput = Join-Path $buildDir 'input\Donkey-Kong-World-Rev1.nes'

if (-not (Test-Path -LiteralPath $RecompExe -PathType Leaf)) {
    throw "NESRecomp CLI not found: $RecompExe. Download the Windows CLI from https://github.com/mstan/nesrecomp/releases and place it in tools\nesrecomp.exe."
}
if (-not (Test-Path -LiteralPath $normalZip -PathType Leaf)) {
    throw "Normal NES ZIP not found: $normalZip"
}
if (-not (Test-Path -LiteralPath $originalEdition -PathType Leaf)) {
    throw "Original Edition ROM not found: $originalEdition"
}

$normalSha1 = '6F0AE51888043F04D8AAA8AAB005B9B6CE1DFE81'
$originalSha1 = 'EE3603417CCB2058866B6C16396503609EF272AE'
$normalEntryName = 'Donkey Kong (World) (Rev 1).nes'

function Assert-Sha1([string]$Path, [string]$Expected) {
    $actual = (Get-FileHash -LiteralPath $Path -Algorithm SHA1).Hash
    if ($actual -ne $Expected) {
        throw "SHA-1 mismatch for '$Path': expected $Expected, got $actual"
    }
}

New-Item -ItemType Directory -Force -Path (Split-Path -Parent $normalInput), $buildDir | Out-Null
Add-Type -AssemblyName System.IO.Compression.FileSystem
$zip = [IO.Compression.ZipFile]::OpenRead($normalZip)
try {
    $entry = $zip.GetEntry($normalEntryName)
    if ($null -eq $entry) { throw "ZIP member not found: $normalEntryName" }
    $entryStream = $entry.Open()
    try {
        $output = [IO.File]::Create($normalInput)
        try { $entryStream.CopyTo($output) } finally { $output.Dispose() }
    } finally { $entryStream.Dispose() }
} finally { $zip.Dispose() }

Assert-Sha1 $normalInput $normalSha1
Assert-Sha1 $originalEdition $originalSha1

$variants = @(
    @{ Name = 'normal'; Rom = $normalInput; Output = (Join-Path $buildDir 'normal') },
    @{ Name = 'original-edition'; Rom = $originalEdition; Output = (Join-Path $buildDir 'original-edition') }
)

foreach ($variant in $variants) {
    Write-Host "Generating $($variant.Name) from $([IO.Path]::GetFileName($variant.Rom))"
    & $RecompExe build --rom $variant.Rom --output $variant.Output
    if ($LASTEXITCODE -ne 0) {
        throw "NESRecomp failed for variant '$($variant.Name)' with exit code $LASTEXITCODE"
    }
}

Write-Host 'Both ROM variants were translated into separate generated projects.'
Write-Host 'For the integrated two-image Windows runner, use build-hybrid.ps1.'
