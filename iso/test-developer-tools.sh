#!/bin/bash
# Run inside a booted GalactOS image as a regular user.
set -euo pipefail
for tool in nova orbit podman podman-compose ss free jq; do
    command -v "$tool" >/dev/null || { echo "Missing $tool" >&2; exit 1; }
done
work=$(mktemp -d)
trap 'rm -rf -- "$work"' EXIT
cd "$work"
printf '%s\n' '{"scripts":{"dev":"node server.js"}}' > package.json
nova project adopt --yes --non-interactive --json | jq -e '.language == "node"' >/dev/null
nova project onboard --dry-run --json | jq -e '.applied == false' >/dev/null
nova dev --dry-run | grep -q 'npm'
nova project doctor --json | jq -e '.status == "ok" or .status == "warning"' >/dev/null
nova system resources --json | jq -e '.cpu_count > 0' >/dev/null
nova ports --json | jq -e 'type == "array"' >/dev/null
nova container dockerfile --non-interactive --language node --version 22 --port 3000
grep -q 'EXPOSE 3000' Dockerfile
nova container logs --help | grep -q -- '--tail'
# Check the installed Python package without configuring or calling a model.
(cd /opt/orbit && ./venv/bin/python -B -c 'from tools.registry import log_audit_event; import workspace')
echo "Developer tools smoke checks passed"
