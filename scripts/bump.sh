#!/usr/bin/env bash
# Point the add-on at a Scryer version: bump.sh 0.23.4
# Does nothing if the add-on already uses it.
set -euo pipefail
cd "$(dirname "$0")/.."

new="${1:?usage: bump.sh VERSION}"
[[ "$new" =~ ^[0-9]+\.[0-9]+\.[0-9]+$ ]] || { echo "bad version: $new" >&2; exit 1; }

old="$(sed -nE 's|^FROM ghcr\.io/scryer-media/scryer:(.+)$|\1|p' scryer/Dockerfile)"
[ -n "$old" ] || { echo "cannot read the current version from the Dockerfile" >&2; exit 1; }
[ "$old" = "$new" ] && exit 0

# Never move backwards, for example when a release is withdrawn.
if [ "$(printf '%s\n%s\n' "$old" "$new" | sort -V | tail -n 1)" != "$new" ]; then
    echo "$new is older than $old; leaving the add-on alone" >&2
    exit 0
fi

sed -i -E "s|^(FROM ghcr\.io/scryer-media/scryer:).+$|\1$new|" scryer/Dockerfile
sed -i -E "s|^version: .*$|version: \"$new.1\"|" scryer/config.yaml

{
    printf '# Changelog\n\n## %s.1\n\n' "$new"
    printf -- '- Scryer %s ([release notes](https://github.com/scryer-media/scryer/releases/tag/scryer-v%s))\n' "$new" "$new"
    tail -n +2 scryer/CHANGELOG.md
} > scryer/CHANGELOG.tmp
mv scryer/CHANGELOG.tmp scryer/CHANGELOG.md
