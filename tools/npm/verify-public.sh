#!/usr/bin/env bash
# Download, compare and install the public pair without user credentials.
set -euo pipefail
version=${1:?pass the version without v}
bundle=$(cd "${2:?pass the release directory}" && pwd)
work=$(mktemp -d)
trap 'rm -rf "$work"' EXIT
cd "$work"
unset WVL_STDLIB WVL_REFERENCE NODE_PATH NODE_AUTH_TOKEN NPM_TOKEN
export npm_config_userconfig=/dev/null npm_config_cache=$work/cache
export npm_config_registry=https://registry.npmjs.org/
export npm_config_ignore_scripts=true npm_config_prefer_online=true
for name in wavelet lawspec; do
    pkg=@goforgedev/$name
    test "$(npm view "$pkg" version)" = "$version"
    test "$(npm view "$pkg@$version" repository.url)" = \
        git+https://github.com/goforgedev/wavelet.git
    blob=$(npm pack "$pkg@$version" --silent)
    file=$name-$version.tgz
    if test "$name" = lawspec; then file=goforgedev-$file; fi
    cmp "$blob" "$bundle/$file"
done
test "$(npm view "@goforgedev/lawspec@$version" dependencies --json |
    node -pe 'JSON.parse(require("node:fs").readFileSync(0))["@goforgedev/wavelet"]')" = "$version"
npm install --prefix "$work/fresh" --cache "$work/new-cache" --no-audit --no-fund \
    @goforgedev/lawspec @goforgedev/wavelet
export PATH="$work/fresh/node_modules/.bin:$PATH"
test "$(command -v wvl)" = "$work/fresh/node_modules/.bin/wvl"
test "$(command -v lawspec)" = "$work/fresh/node_modules/.bin/lawspec"
test "$(wvl --version)" = "Wavelet $version"
test "$(lawspec --version)" = "LawSpec $version"
wvl --version
lawspec --version
wvl doctor --check
examples="$work/fresh/node_modules/@goforgedev/wavelet/source/examples/lawspec/views"
lawspec convert "$examples/canonical" --to py
diff -r "$examples/py" lawspec-py
wvl spec convert lawspec-py --to canonical
diff -r "$examples/canonical" lawspec-canonical
lawspec test lawspec-py/atlas.py.lawspec --engine standalone
lawspec project rules
echo 'Public GoForge metadata, archives, fresh installation and execution passed'
