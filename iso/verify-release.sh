#!/bin/bash
# Usage: bash iso/verify-release.sh output/galactos.iso output/nova.deb output/orbit.deb
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
iso=$(realpath "$1"); nova=$(realpath "$2"); orbit=$(realpath "$3")
bash "$here/verify-packages.sh" "$nova" "$orbit"
catalog=$(xorriso -indev "$iso" -report_el_torito plain 2>/dev/null)
grep -Eq 'boot img.*BIOS' <<<"$catalog"
grep -Eq 'boot img.*UEFI' <<<"$catalog"
# Require one contiguous extent and read SquashFS directly from the final ISO.
extents=$(xorriso -indev "$iso" -find /live/filesystem.squashfs -exec report_lba -- 2>/dev/null | awk -F, '/^File data lba:/{print $2+0}')
[[ "$extents" =~ ^[1-9][0-9]*$ ]]
read_live() { unsquashfs -processors 1 -o "$((extents * 2048))" -cat "$iso" "$1"; }
expected=$(read_live usr/share/galactos/packages.sha256)
for name in nova orbit; do
    deb=${!name}
    digest=$(sha256sum "$deb" | cut -d' ' -f1)
    grep -Fxq "$digest  $name.deb" <<<"$expected"
    version=$(dpkg-deb -f "$deb" Version)
    read_live usr/share/galactos/package-versions.txt | grep -Fx "$name"$'\t'"$version"
done
for file in usr/bin/nova usr/bin/orbit opt/orbit/project_context.py opt/orbit/orbit_metrics.py opt/orbit/repl.py; do
    deb="$orbit"
    if [[ $file == usr/bin/nova ]]; then deb="$nova"; fi
    payload=$(dpkg-deb --fsys-tarfile "$deb" | tar -xOf - "./$file" | sha256sum)
    [[ $(read_live "$file" | sha256sum) == "$payload" ]]
done
read_live usr/local/bin/galactos-install | cmp - "$here/installer/galactos-install"
read_live usr/local/bin/galactos-metrics | cmp - "$here/galactos-metrics"
read_live usr/local/bin/galactos-check | cmp - "$here/test-developer-tools.sh"
echo 'ISO, package pair, boot entries, installer and metrics verified.'
