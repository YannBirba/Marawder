#!/usr/bin/env bash
# Downloads public sample RAW files from the rawpy project, for benchmarks only.
# They are not committed: the licence of each photo is not stated.
set -euo pipefail
dir="${1:?usage: fetch_samples.sh <folder>}"
mkdir -p "$dir"
base=https://raw.githubusercontent.com/letmaik/rawpy/v0.28.0/test
for name in iss030e122639.NEF iss042e297200.NEF \
  RAW_CANON_5DMARK2_PREPROD.CR2 RAW_CANON_40D_SRAW_V103.CR2; do
  curl -fsSL -o "$dir/$name" "$base/$name"
  echo "$dir/$name"
done
