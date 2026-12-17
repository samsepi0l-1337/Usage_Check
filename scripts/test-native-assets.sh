#!/usr/bin/env bash
# Check the asset contract without Cargo, npm, or any local app data.
set -euo pipefail

root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
scratch="$(mktemp -d)"
trap 'rm -rf "$scratch"' EXIT
mkdir -p "$scratch/scripts" "$scratch/src-tauri" "$scratch/bin"
cp "$root/scripts/"{bootstrap-dev,build-edition}.sh "$scratch/scripts/"
cp "$root/src-tauri/tauri.conf.json" "$scratch/src-tauri/"
dist="$scratch/ui/dist"
printf '%s\n' '<!doctype html><html><body></body></html>' > "$scratch/expected"

bash "$scratch/scripts/bootstrap-dev.sh"
cmp "$scratch/expected" "$dist/index.html"
bash "$scratch/scripts/bootstrap-dev.sh"
cmp "$scratch/expected" "$dist/index.html"
rm "$dist/index.html"
bash "$scratch/scripts/bootstrap-dev.sh"
cmp "$scratch/expected" "$dist/index.html"

# Exercise the installer wrapper with a recording stand-in, not a native build.
cat > "$scratch/bin/cargo" <<'CARGO'
#!/usr/bin/env bash
set -euo pipefail
printf '%s\n' "$PWD" "$@" > "$ASSET_TEST_CALL"
CARGO
chmod +x "$scratch/bin/cargo"
for bundles in dmg,app nsis,msi; do
  rm "$dist/index.html"
  PATH="$scratch/bin:$PATH" ASSET_TEST_CALL="$scratch/call" \
    bash "$scratch/scripts/build-edition.sh" --bundles "$bundles"
  cmp "$scratch/expected" "$dist/index.html"
  printf '%s\n' "$scratch/src-tauri" tauri build --features custom-protocol --bundles "$bundles" \
    | cmp - "$scratch/call"
done

python3 - "$scratch" "$root" <<'PY'
import json
import sys
from pathlib import Path

root, repo = map(Path, sys.argv[1:])
config_path = root / "src-tauri/tauri.conf.json"
config = json.loads(config_path.read_text())
assets = (config_path.parent / config["build"]["frontendDist"]).resolve()
assert config["app"]["windows"] == []
assert sorted(p.name for p in assets.iterdir()) == ["index.html"]
assert not (repo / "ui/package.json").exists(), "obsolete dashboard still present"
PY
echo "Native asset contract passed (Cargo invocation mocked)."
