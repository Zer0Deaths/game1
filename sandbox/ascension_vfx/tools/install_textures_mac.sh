#!/usr/bin/env bash
# Copies the Glyph Orb PNGs into Roblox Studio's LOCAL content folder on a Mac,
# so rbxasset://textures/ascension/... resolves in Studio with nothing uploaded.
#   bash sandbox/ascension_vfx/tools/install_textures_mac.sh
# A Studio update replaces the app and removes them: just run this again.
set -euo pipefail
here="$(cd "$(dirname "$0")" && pwd)"
app="${ROBLOX_STUDIO_APP:-/Applications/RobloxStudio.app}"
dst="$app/Contents/Resources/content/textures/ascension"
if [ ! -d "$app/Contents/Resources/content/textures" ]; then
  echo "Can't find Studio's content folder under $app" >&2
  echo "Set ROBLOX_STUDIO_APP to where RobloxStudio.app lives and run again." >&2
  exit 1
fi
mkdir -p "$dst"
cp "$here"/../assets/png/glyphorb_*.png "$dst"/
echo "Copied $(ls "$dst" | wc -l | tr -d ' ') textures to $dst"
echo "Restart Studio if it was open."
