#!/bin/sh
# APK may retain a pre-existing/modified manifest and write .apk-new instead.
# Merge required paths into the active file without discarding local entries.
set -eu
manifest=${1:-/etc/arednsysupgrade.d/crow.conf}
mkdir -p "$(dirname "$manifest")"
touch "$manifest"
for entry in /etc/crow.conf /etc/crow.conf.override /usr/local/crow/crow.conf /usr/local/crow/crow.conf.override; do
    if ! grep -qxF "$entry" "$manifest"; then
        # Start on a new line even if a locally edited file lacks a final newline.
        printf '\n%s\n' "$entry" >> "$manifest"
    fi
done
