# Package the release graft.exe into a flat Windows zip.
#
# Layout (flat, archive root):
#   graft.exe          the binary (GUI subsystem in release builds;
#                      icon embedded by apps/desktop/build.rs when
#                      windres is available, graft.ico alongside
#                      either way for shortcuts that want it)
#   graft.ico          app icon
#   README.windows.txt notes + Scoop install hint
#
# Flat layout is deliberate: Scoop extracts .zip to the app dir and
# shims graft.exe from there (remusa/scoop bucket/graft.json).
#
# Usage: packaging/package-windows.ps1 <binary> <version> <out-zip>
#   <version> is the bare cask version, e.g. 0.1.0-77fe9586 (no leading v).
param(
    [Parameter(Mandatory = $true)][string]$Binary,
    [Parameter(Mandatory = $true)][string]$Version,
    [Parameter(Mandatory = $true)][string]$Out
)
$ErrorActionPreference = 'Stop'

$Root = Split-Path -Parent $PSScriptRoot
$Work = Join-Path ([System.IO.Path]::GetTempPath()) ("graft-pkg-" + [guid]::NewGuid().ToString('N'))
$Dir = Join-Path $Work "graft-$Version-windows-x64"
New-Item -ItemType Directory -Force -Path $Dir | Out-Null
try {
    Copy-Item $Binary (Join-Path $Dir 'graft.exe')
    Copy-Item (Join-Path $Root 'apps/desktop/assets/graft.ico') (Join-Path $Dir 'graft.ico')

    $readme = @"
Graft $Version (windows-x64) — unofficial build from the remusa/graft fork.

Manual install: unzip anywhere, run graft.exe. Optional shortcut:
right-click graft.exe > Send to / Create shortcut, set its icon to
graft.ico in this folder.

Scoop (recommended on apollo):  scoop bucket add remusa https://github.com/remusa/scoop
                                scoop install remusa/graft

Unsigned: Windows SmartScreen may warn on first launch — choose
"More info > Run anyway". Upstream: https://github.com/anomalyco/graft
"@
    Set-Content -Path (Join-Path $Dir 'README.windows.txt') -Value $readme -Encoding utf8

    $OutDir = Split-Path -Parent $Out
    if ($OutDir) { New-Item -ItemType Directory -Force -Path $OutDir | Out-Null }
    Compress-Archive -Path "$Dir\*" -DestinationPath $Out -Force
    Write-Host "packaged: $Out"
}
finally {
    Remove-Item -Recurse -Force $Work -ErrorAction SilentlyContinue
}
