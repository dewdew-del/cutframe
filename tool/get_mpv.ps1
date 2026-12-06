# Downloads the full libmpv build and puts libmpv-2.dll in windows\mpv\.
# media_kit's own libmpv has no colour filters (eq, curves), so the live light preview needs this one.
# It is git-ignored (over GitHub's 100 MB limit). Needs 7-Zip (C:\Program Files\7-Zip).
# Run from the repo root: powershell -ExecutionPolicy Bypass -File tool\get_mpv.ps1
$ErrorActionPreference = 'Stop'
$tag = '20261204'
$name = 'mpv-dev-x86_64-20261204-git-97f1d50712.7z'
$url = "https://github.com/shinchiro/mpv-winbuild-cmake/releases/download/$tag/$name"
$seven = 'C:\Program Files\7-Zip\7z.exe'
if (-not (Test-Path $seven)) { Write-Error '7-Zip was not found. Install it from https://www.7-zip.org'; exit 1 }

$work = Join-Path $env:TEMP "cutframe-mpv-$tag"
New-Item -ItemType Directory -Force $work | Out-Null
$archive = Join-Path $work $name
if (-not (Test-Path $archive)) { Invoke-WebRequest $url -OutFile $archive }
& $seven x -y "-o$work\x" $archive libmpv-2.dll | Out-Null
$dest = Join-Path $PSScriptRoot '..\windows\mpv'
New-Item -ItemType Directory -Force $dest | Out-Null
Copy-Item "$work\x\libmpv-2.dll" $dest -Force
Write-Host "libmpv-2.dll ($tag) copied to windows\mpv"
