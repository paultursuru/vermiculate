#!/bin/sh
# Fabrique l'icône de l'app à partir de logo.png (nécessite ImageMagick).
set -e
cd "$(dirname "$0")"
set_dir=Sources/Assets.xcassets/AppIcon.appiconset
mkdir -p "$set_dir"
printf '{ "info": { "author": "xcode", "version": 1 } }\n' > Sources/Assets.xcassets/Contents.json
# Gabarit macOS : carré arrondi de 824 px centré sur 1024 px transparents.
magick logo.png -shave 3x3 -resize 824x824! -alpha set \
  \( -size 824x824 xc:none -fill white -draw "roundrectangle 0,0 823,823 185,185" \) \
  -compose DstIn -composite -compose Over -background none -gravity center -extent 1024x1024 \
  PNG32:"$set_dir/icon_1024.png"
images=""
for size in 16 32 128 256 512; do
  for scale in 1 2; do
    pixels=$((size * scale))
    [ "$pixels" = 1024 ] || magick "$set_dir/icon_1024.png" -resize ${pixels}x${pixels} PNG32:"$set_dir/icon_$pixels.png"
    images="$images${images:+,}
    { \"idiom\": \"mac\", \"size\": \"${size}x${size}\", \"scale\": \"${scale}x\", \"filename\": \"icon_$pixels.png\" }"
  done
done
printf '{\n  "images": [%s\n  ],\n  "info": { "author": "xcode", "version": 1 }\n}\n' "$images" > "$set_dir/Contents.json"
