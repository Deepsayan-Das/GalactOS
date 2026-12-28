#!/bin/bash
# Install a verified pair in a disposable copy of an existing live rootfs.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
root=$(realpath "${1:?rootfs copy}")
out=$(realpath "${2:?artifact directory}")
[[ "$root" != / && -d "$root/opt/orbit/venv" && -f "$root/etc/galactos-staging" ]]
cd "$out"
bash "$here/verify-packages.sh" nova.deb orbit.deb > packages.sha256
sha256sum -c packages.sha256
cp nova.deb orbit.deb "$root/tmp/"
chroot "$root" dpkg -i /tmp/nova.deb /tmp/orbit.deb
rm "$root/tmp/nova.deb" "$root/tmp/orbit.deb"
chroot "$root" dpkg --audit
chroot "$root" /opt/orbit/venv/bin/python -B -m pip check
for item in installer/galactos-install galactos-metrics test-developer-tools.sh; do
    name=$(basename "$item")
    if [[ "$name" = test-developer-tools.sh ]]; then name=galactos-check; fi
    install -Dm755 "$here/$item" "$root/usr/local/bin/$name"
done
chroot "$root" nova version
chroot "$root" nova project onboard --help | grep -- '--dry-run'
chroot "$root" nova ports --help | grep -- '--json'
chroot "$root" nova container logs --help | grep -- '--tail'
chroot "$root" /bin/sh -c 'cd /opt/orbit && venv/bin/python -B -c "import repl, workspace, orbit_metrics, project_context"'
chroot "$root" dpkg-query -W nova orbit | tee package-versions.txt
mkdir -p "$root/usr/share/galactos"
cp packages.sha256 package-versions.txt "$root/usr/share/galactos/"
rm "$root/etc/galactos-staging"
