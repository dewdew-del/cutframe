# Copies ffmpeg.exe and ffprobe.exe into windows\ffmpeg\ so the build bundles them next to cutframe.exe.
# They are git-ignored (each is over GitHub's 100 MB limit). Needs ffmpeg installed, e.g.:
#   winget install Gyan.FFmpeg
# Run from the repo root: powershell -ExecutionPolicy Bypass -File tool\get_ffmpeg.ps1
$ErrorActionPreference = 'Stop'
$dest = Join-Path $PSScriptRoot '..\windows\ffmpeg'
New-Item -ItemType Directory -Force $dest | Out-Null
foreach ($name in 'ffmpeg', 'ffprobe') {
    $cmd = Get-Command "$name.exe" -ErrorAction SilentlyContinue
    if (-not $cmd) {
        Write-Error "$name.exe was not found. Install it with: winget install Gyan.FFmpeg"
        exit 1
    }
    $src = $cmd.Source
    $item = Get-Item $src
    if ($item.LinkType) { $src = $item.Target | Select-Object -First 1 } # winget installs a link
    Copy-Item $src (Join-Path $dest "$name.exe") -Force
    Write-Host "Copied $name.exe from $src"
}
