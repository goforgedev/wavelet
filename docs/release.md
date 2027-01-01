# Release Wavelet

Use the matching npm compiler or [bootstrap from beta.12](format.md#bootstrap-from-the-previous-npm-release) to pick up typed Hegel selection before rebuilding this tree. Use Node 26, npm, Git, tar, zip, unzip, shasum, Z3, Chrome and an authenticated GitHub CLI. The tested build host is macOS on Apple Silicon.

## Production qualification

Run `python3 -B tools/frontier.py --release` for the [1.0 requirements](roadmap/README.md#production-requirements-for-10).
It returns a nonzero status while requirements remain. The development
CLI refuses to build or check a stable 1.0 or later release when
`prodEvidence` or any dependency is open. Prereleases can still be
tested and packaged. The graph records evidence. Running a release
command does not execute the cloud lifecycle tests or grant approval
to publish.

## Prepare the source

Use a clean clone of [goforgedev/wavelet](https://github.com/goforgedev/wavelet) with the changes for release already committed. Install the formatting hook once per clone with `wvl format --install-hook`. Run each block from the repository root and stop on any error.

Set the version without a leading `v`. The example uses beta.13. Choose an unused version for a new publication.

```sh
git switch main
git pull --ff-only
VERSION=0.25.0-beta.13
wvl release bump "$VERSION"
wvl format --check .
git diff -- README.md compiler/driver/kit.rs.wvl tools/npm/lawspec/package.json
git add README.md compiler/driver/kit.rs.wvl tools/npm/lawspec/package.json
git commit -m "Prepare Wavelet $VERSION"
```

## Build and verify

```sh
wvl release build "$VERSION"
wvl release check "$VERSION"
BUNDLE=".artifacts/$VERSION/release"
cat "$BUNDLE/manifest.json"
```

Build exports the committed tree, rebuilds the compiler, emits example pages and packages a ZIP and two npm tarballs. The [release plan](../compiler/driver/release.rs.wvl) defines the package metadata and acceptance commands. Checks compare the commit, checksums, license, compiler stages and installed executables. They exercise both packages in temporary directories with reference-toolchain fallback disabled. The Wavelet archives check Wasm execution and an alternate entry. The ZIP also runs the proof, formatter, browser and WebGL checks. Run the [target matrix](targets.md#checking-the-compiler) with the packaged executable on hosts with the corresponding tools.

Build refuses to overwrite a bundle. If a check fails after a source change, move the old bundle aside, commit the fix and build again. Give any already published version a new number.

## Publish a beta

Review the manifest and confirm the origin points to the public repository. These commands push the current branch and annotated tag together, then create a public GitHub prerelease with all five assets.

```sh
git remote get-url origin
git tag -a "v$VERSION" -m "Wavelet $VERSION"
git push --atomic origin main "v$VERSION"
gh release create "v$VERSION" --verify-tag --prerelease --title "Wavelet $VERSION" --generate-notes \
  "$BUNDLE/Wavelet-$VERSION.zip" "$BUNDLE/wavelet-$VERSION.tgz" \
  "$BUNDLE/goforgedev-lawspec-$VERSION.tgz" "$BUNDLE/manifest.json" "$BUNDLE/SHA256SUMS"
```

If the upload fails after the push, check `gh release view "v$VERSION"` before retrying. Keep the existing tag.

## Publish the same archive to npm

Sign in with an account that can publish under `@goforgedev`. Run `npm login` if `npm whoami` fails. Check that the package name and version in the dry run match the intended release. Approve the publication in the browser when npm asks.

```sh
npm whoami
npm publish "$BUNDLE/wavelet-$VERSION.tgz" --access public --tag latest --dry-run
npm publish "$BUNDLE/wavelet-$VERSION.tgz" --access public --tag latest
```

During the public beta, `latest` makes the current beta available through a plain `npm install -g @goforgedev/wavelet`. Once a stable version ships, reserve `latest` for stable releases and publish prereleases with `--tag beta`.

The registry can take several minutes to serve the package after a successful publish. The first release may temporarily show `0.0.0-stage` or return HTTP 404. The package metadata may appear before the archive becomes downloadable. Wait for `npm view @goforgedev/wavelet version --prefer-online` to print the intended version. If it takes unusually long, inspect `npm dist-tag ls @goforgedev/wavelet` and `npm stage list @goforgedev/wavelet`. Repeating the publish while npm is processing the same version can produce HTTP 409.

## Check the public install

Test the default registry install with an empty cache and a separate installation prefix. Verify the printed version matches the release and the grammar prints `42`.

```sh
PREFIX=$(mktemp -d)
ARCHIVE=$(npm pack "@goforgedev/wavelet@$VERSION" --silent --pack-destination "$PREFIX" \
  --userconfig /dev/null --cache "$PREFIX/cache" --registry=https://registry.npmjs.org/)
cmp "$PREFIX/$ARCHIVE" "$BUNDLE/wavelet-$VERSION.tgz"
npm install --global --prefix "$PREFIX" --cache "$PREFIX/cache" \
  --userconfig /dev/null --registry=https://registry.npmjs.org/ @goforgedev/wavelet
"$PREFIX/bin/wvl" --version
test "$("$PREFIX/bin/wvl" --version)" = "Wavelet $VERSION"
"$PREFIX/bin/wvl" run tests/grammar/arithmetic.rs.wvl
```

The GitHub release also hosts the same tarball at `https://github.com/goforgedev/wavelet/releases/download/v$VERSION/wavelet-$VERSION.tgz`.

## Companion LawSpec package

The release tool builds both tarballs and checks their versions, repository
URLs and matching dependency in a clean installation. After verifying the
Wavelet archive from npm, publish the exact companion archive and check
both tools from a fresh prefix.

```sh
npm publish "$BUNDLE/goforgedev-lawspec-$VERSION.tgz" --access public --tag latest --dry-run
npm publish "$BUNDLE/goforgedev-lawspec-$VERSION.tgz" --access public --tag latest
bash tools/npm/verify-public.sh "$VERSION" "$BUNDLE"
```

Confirm browser approvals when npm prompts. A local build, authenticated
metadata lookup or publish acknowledgement alone does not establish
public availability. Preserve existing release archives byte for byte.
