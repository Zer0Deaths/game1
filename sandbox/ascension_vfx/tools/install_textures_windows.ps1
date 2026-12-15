# Copies the Glyph Orb PNGs into Roblox Studio's LOCAL content folder on Windows,
# so rbxasset://textures/ascension/... resolves in Studio with nothing uploaded.
#   powershell -ExecutionPolicy Bypass -File sandbox\ascension_vfx\tools\install_textures_windows.ps1
# A Studio update makes a new version folder: just run this again.
$versions = Join-Path $env:LOCALAPPDATA "Roblox\Versions"
$studio = Get-ChildItem $versions -Directory | Where-Object { Test-Path (Join-Path $_.FullName "RobloxStudioBeta.exe") } | Sort-Object LastWriteTime -Descending | Select-Object -First 1
if (-not $studio) { Write-Error "Can't find Roblox Studio under $versions"; exit 1 }
$dst = Join-Path $studio.FullName "content\textures\ascension"
New-Item -ItemType Directory -Force -Path $dst | Out-Null
Copy-Item (Join-Path $PSScriptRoot "..\assets\png\glyphorb_*.png") $dst
Write-Host "Copied textures to $dst. Restart Studio if it was open."
