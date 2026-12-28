#!/bin/bash
set -euo pipefail
source "$(dirname "$0")/galactos-install"

getent() {
    case "$1:$2" in
        passwd:daemon|group:staff) return 0 ;;
        passwd:unavailable) return 3 ;;
        *) return 2 ;;
    esac
}
for invalid in root daemon staff 9user unavailable 'bad name'; do
    if account_available "$invalid"; then echo "accepted $invalid"; exit 1; fi
done
account_available galactos_test_42
has_install_space 12000000000 8000000000
if has_install_space 12000000000 11000000000; then exit 1; fi
if has_install_space 12000000000 ""; then exit 1; fi
if command -v rsync >/dev/null; then
    fixture=$(mktemp -d)
    trap 'rm -rf -- "$fixture"' EXIT
    mkdir -p "$fixture/src"/{usr,run,mnt,media,home/galactos} "$fixture/dest"
    for path in usr run mnt media home/galactos; do
        printf 0123456789 > "$fixture/src/$path/data"
    done
    [[ $(copy_bytes "$fixture/src" "$fixture/dest") == 10 ]]
    [[ ! -e "$fixture/dest/usr" ]]
fi
echo "Installer preflight checks passed"
