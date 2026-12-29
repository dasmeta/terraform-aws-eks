#!/usr/bin/env bash
# Plans tests/node_root_volume.tftest.hcl and asserts every run's planned launch templates, node groups and
# KMS resources (see check.py for why the assertions cannot live in the test file).
#
# Credential-free: all providers are mocked. Run from anywhere:  tests/node-root-volume/run.sh
set -euo pipefail

cd "$(dirname "$0")/../.."
out=$(mktemp)
trap 'rm -f "$out"' EXIT

terraform init -backend=false -input=false >/dev/null
terraform test -filter=tests/node_root_volume.tftest.hcl -json -verbose >"$out" || {
  echo "terraform test failed:" >&2
  python3 -c 'import json,sys
for l in open(sys.argv[1]):
    try: e = json.loads(l)
    except ValueError: continue
    if e.get("type") == "diagnostic" and e["diagnostic"]["severity"] == "error": print(e["@message"])' "$out" >&2
  exit 1
}
python3 tests/node-root-volume/check.py "$out"
