#!/bin/bash
# Check both Debian release artifacts as one incoming set, without executing payloads.
set -euo pipefail
for name in nova orbit; do
    deb=$1
    shift
    [[ $(dpkg-deb -f "$deb" Package) == "$name" ]]
    [[ $(dpkg-deb -f "$deb" Architecture) == amd64 ]]
    dpkg --validate-version "$(dpkg-deb -f "$deb" Version)"
    listing=$(dpkg-deb --fsys-tarfile "$deb" | tar -tf -)
    grep -Fxq "./usr/bin/$name" <<<"$listing"
    if grep -Eq '(^|/)(\.env|\.git|\.orbit|config\.yaml|audit\.log)(/|$)' <<<"$listing"; then
        echo "Private files found in $deb" >&2
        exit 1
    fi
    if [[ "$name" == orbit ]]; then
        for item in usr/bin/orbit-configure opt/orbit/{workspace.py,project_context.py,orbit_metrics.py,repl.py,venv/bin/python}; do
            grep -Fxq "./$item" <<<"$listing"
        done
    fi
    sha256sum "$deb"
done
