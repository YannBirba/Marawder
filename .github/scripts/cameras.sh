#!/bin/sh
# Downloads RAW files from many cameras, to check that their previews can be
# read. They belong to their authors: used here, never kept nor published.
# usage: cameras.sh FOLDER
set -eu
git clone -q --depth 1 --filter=blob:none --no-checkout \
  https://github.com/drewnoakes/metadata-extractor-images.git /tmp/cameras
cd /tmp/cameras
for type in cr3:40 cr2:25 nef:25 arw:25 dng:40; do
  # Left out: JPEG files renamed to .nef, and empty BigTIFF files.
  git ls-tree -r --name-only HEAD | grep -vE "Issue 247|bigtiff" | grep -iE "\.${type%:*}$" | head -n "${type#*:}"
done > /tmp/cameras.txt
wc -l < /tmp/cameras.txt
git checkout -q HEAD --pathspec-from-file=/tmp/cameras.txt
mkdir -p "$1"
while read -r file; do cp "$file" "$1/$(echo "$file" | tr '/ ' '__')"; done < /tmp/cameras.txt
du -sh "$1"
