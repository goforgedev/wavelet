# Wavelet Explore

Explore joins LawSpec and Atlas as a dogfooding application. The delivery
unit is `@goforgedev/wavelet-explore`, with its own `wvl-explore --serve`.
A user installing the compiler or LawSpec should receive no Explore site,
assets or runtime dependency. An Explore user should need only Node and a
browser. Keep publishing and versioning separate.

## What exists

The local 0.1.0-local.1 pilot is in a separate checkout. The curriculum
and action comparison use Wavelet. Browser controls, parts of the Logo
engine and the HTTP service contain handwritten JavaScript. The contention
lesson has a Python build step. The computer science track is planned.
This repository change neither publishes the package nor imports that
other checkout's work in progress.

To reproduce the [pilot check](../../tests/explore/package.py), point
`WVL_EXPLORE` to the directory containing its package.json. The sibling
`contention` directory is needed for the baseline build.

```sh
export WVL_EXPLORE=/path/to/checkout/lessons/explore
python3 -B tools/frontier.py --wvl "$WVL" --start exploreBaseline
bash tests/explore/logo.sh "$WVL"
```

The clean scratch build produced a 150,850-byte archive. The Node tests
replayed twelve lesson drafts and answers on JS and Wasm at four seeds.
An offline install with lifecycle scripts disabled served GET and HEAD
requests on all five routes with only Node on PATH, rejected an unknown
route and refused POST. This measures the local pilot. Browser automation,
implementation language and public installation are separate gates. The
archive size is a comparison point for future builds.

## Dependencies and exit tests

The [release graph](frontier.json) keeps the package outside compiler
distribution. Reusable library work feeds `commonLibrary`. The curriculum
must use the same public libraries as other Wavelet applications.

| Node | First integration test |
| --- | --- |
| `exploreSource` | Version reproducible package inputs, font licenses, failed drafts, correct actions, drawings and saved work. Keep generated files traceable to their sources. |
| `browserFiles` | Grant a file from a user gesture, read bounded UTF-8, cancel safely, save text, export an image and release temporary handles. |
| `editor` | Preserve cursor position and selection across indentation, paste, undo, composition and multi-code-unit text. |
| `httpServer` | Send typed HTML, modules and binary assets. Verify listener, stream and connection ownership during disconnect, cancellation and shutdown. |
| `browserLaunch` | Open only the granted loopback origin on explicit request. Test wrong hosts and ports, unavailable launchers and no-launch operation. |
| `logoRuntime` | Extend [LittleLogo](../../examples/languages/logo.rs.wvl) against all lesson traces, including seeded random walks, multiple turtles, bounded recursion and return home. |
| `exploreLessons` | Run curriculum, hints and challenge evaluation in Wavelet. Catch wrong action order even when the drawing is identical. Retain the Alice and Bob pool exercise and its broken implementation. |
| `exploreControls` | Port controls, editor, Canvas drawing and animation with Application, UI, DOM, DOMEvents and BrowserStorage. Restore existing drafts and progress. |
| `exploreServer` | Author CLI parsing, startup, routes and shutdown in Wavelet. Keep `--serve`, `--open`, `--port`, port zero and collision behavior. |
| `exploreLaws` | Run Python-style LawSpec against application code. Mutate a solution, lifetime, saved value and response. Record counterexamples and replay them. |
| `exploreBrowsers` | Run 12 lessons × 2 engines × 2 browsers, with positive and negative controls. Verify actual engine identity, visual output, file round trips, persistence and the separate industry lab. |
| `explorePackage` | Check generated artifacts against their Wavelet sources, test both compiler archives for exclusion, then repeat clean installation from the registry after publication. |

Prefer Python-style modules for CLI, server, curriculum, browser and Logo
code and `.py.lawspec` specifications. Generated JS and Wasm are expected.
Each handwritten platform adapter needs a reusable typed interface and an
explicit capability boundary. No application behavior may remain in a
handwritten JavaScript adapter, HTML script or Python build step at exit.
