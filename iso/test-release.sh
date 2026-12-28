#!/bin/bash
# Run after building, with local nova.deb and orbit.deb together in the output directory.
set -euo pipefail
here=$(cd "$(dirname "$0")" && pwd)
iso=$(realpath "${1:?ISO path required}")
out=$(realpath "${2:?artifact directory required}")
extra=()
if [[ ${3:-} == --install ]]; then extra+=(--install); fi
bash "$here/verify-release.sh" "$iso" "$out/nova.deb" "$out/orbit.deb"
python3 "$here/boot-test.py" "$iso" bios | tee "$out/bios.json"
python3 "$here/boot-test.py" "$iso" uefi "${extra[@]}" | tee "$out/uefi.json"
