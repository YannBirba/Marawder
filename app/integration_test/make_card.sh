#!/bin/sh
# A small memory card for journey_test.dart: two shoots, the second with a burst.
# Needs ImageMagick and ExifTool. usage: make_card.sh FOLDER
set -eu
mkdir -p "$1"
n=100
shot() { # time, seed, blur
  n=$((n + 1))
  file="$1/IMG_0$n.JPG"
  convert -size 300x200 -seed "$3" plasma:tan-navy -resize 1500x1000 \
    -seed "$3" -attenuate 0.5 +noise Gaussian -blur "$4" -quality 88 "$file"
  exiftool -q -overwrite_original -Make=Canon '-Model=Canon EOS R6' "-AllDates=2026:12:27 $2" "$file"
  touch -d "2026-12-27 $2" "$file"
}
for m in 10 13 16 19; do shot "$1" "09:$m:05" "$m" 0; done
for s in 0 1 2 3 4; do shot "$1" "16:40:0$s" 7 $((s % 2 * 5)); done
for m in 45 46 47; do shot "$1" "16:$m:10" "$m" 0; done
