#!/bin/sh
# Fabrique l'icône de l'app à partir de logo.png (nécessite ImageMagick).
set -e
cd "$(dirname "$0")"
icon=Sources/AppIcon.icon
mkdir -p "$icon/Assets"
# Le motif occupe tout le carré : c'est macOS qui découpe les coins.
magick logo.png -shave 3x3 -resize 1024x1024! PNG32:"$icon/Assets/motif.png"
cat > "$icon/icon.json" <<'JSON'
{
  "groups": [
    {
      "layers": [ { "image-name": "motif.png", "name": "motif", "glass": false } ],
      "shadow": { "kind": "none", "opacity": 0 },
      "specular": false,
      "translucency": { "enabled": false, "value": 0 }
    }
  ],
  "supported-platforms": { "squares": [ "macOS" ] }
}
JSON
