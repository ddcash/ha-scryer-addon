#!/usr/bin/env bash
# Print the newest stable Scryer server version, such as 0.23.3.
set -euo pipefail

version="$(gh api 'repos/scryer-media/scryer/releases?per_page=100' \
    --jq '.[] | select(.draft == false and .prerelease == false) | .tag_name' |
    sed -nE 's/^scryer-v([0-9]+\.[0-9]+\.[0-9]+)$/\1/p' |
    sort -V | tail -n 1)"

if [ -z "$version" ]; then
    echo "no Scryer release found; has the tag format changed?" >&2
    exit 1
fi
echo "$version"
