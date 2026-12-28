#!/bin/bash
# Build local packages from sibling sources, using a prepared Debian 13 Orbit venv.
set -euo pipefail
root=$(realpath "${1:?disposable prepared rootfs required}")
out=$(realpath "${2:?empty output directory required}")
src=$(realpath "$(dirname "$0")/../..")
revision=${3:?local revision required}
[[ "$root" != / && "$revision" =~ ^[0-9]+$ && -x "$out/nova" ]]
[[ ! -e "$out/orbit.deb" && ! -e "$out/nova.deb" ]]
diff --strip-trailing-cr "$root/opt/orbit/requirements.txt" "$src/orbit/requirements.txt"
stage=$(mktemp -d)
for name in orbit nova; do
    mkdir -p "$stage/$name/"{usr/bin,DEBIAN}
    current=$(chroot "$root" dpkg-query -W -f='${Version}' "$name")
    version="$current+galactos$revision"
    if [[ "$name" == orbit ]]; then
        pkg="$stage/orbit/opt/orbit"
        mkdir -p "$pkg"
        cp -a "$root/opt/orbit/venv" "$pkg/"
        cd "$src/orbit"
        cp ./*.py requirements.txt requirements.lock README.md INDEX.md PROVIDERS.md "$pkg/"
        for d in commands context providers rag tools; do
            mkdir "$pkg/$d"
            cp "$d/"*.py "$pkg/$d/"
        done
        for tool in orbit orbit-configure; do
            install -m755 "packaging/debian/$tool" "$stage/orbit/usr/bin/$tool"
            sed -i 's/\r$//' "$stage/orbit/usr/bin/$tool"
        done
        sed -e 's/\r$//' -e "s/^Version:.*/Version: $version/" packaging/debian/control > "$stage/orbit/DEBIAN/control"
    else
        install -m755 "$out/nova" "$stage/nova/usr/bin/nova"
        cat > "$stage/nova/DEBIAN/control" <<EOF
Package: nova
Version: $version
Architecture: amd64
Maintainer: GalactOS <deepsayandas274@gmail.com>
Recommends: iproute2, procps
Suggests: podman, podman-compose
Description: Nova developer CLI for GalactOS
EOF
    fi
    dpkg-deb --root-owner-group -Zgzip -z2 --build "$stage/$name" "$out/$name.deb"
done
echo "Packaging staging directory $stage"
