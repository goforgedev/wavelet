# Wavelet Explore

Explore joins LawSpec and Atlas as a dogfooding application. The delivery
unit is `@goforgedev/wavelet-explore`, with its own `wvl-explore --serve`.
A user installing the compiler or LawSpec should receive no Explore site,
assets or runtime dependency. An Explore user should need only Node and a
browser. Keep publishing and versioning separate.

## What works in the checkout

The [package](../../lessons/explore/README.md) builds from the tracked
sources. Use a compiler rebuilt from this checkout. The published beta.15
compiler predates the browser launch effect. Node 26 is the only runtime
required outside the browser. The site has no runtime npm dependencies.

| Part | Current implementation |
| --- | --- |
| Curriculum and checking | [Course](../../lessons/explore/course.rs.wvl) defines guides, hints, examples, starters, solutions, seed order, trial state and action verdicts. The UI still invokes the engines and adapts their traces. |
| Logo | Choose **Wavelet (preview)** for [LittleLogoRuntime](../../stdlib/languages/logo.rs.wvl) compiled to JavaScript. The two pilot engines are available for comparison. The Wavelet Wasm backend still rejects the floating-point host primitive `host_f`. |
| Drafts | [Storage](../../lessons/explore/browser/README.md) reads the original keys through an untagged origin adapter. The [editor](../../docs/editor.md) handles selections, history and composition. |
| Site | [Server](../../lessons/explore/server.rs.wvl) and [routes](../../lessons/explore/routes.rs.wvl) use [HttpServer](../local-sites.md) and [LocalBrowser](../browser-launch.md). The Node adapter supplies sockets, file grants, stream transport and process signals. |
| Industry | The [connection pool lab](../../lessons/contention/README.md) checks three properties on 256 slots and includes a broken return path. Its build no longer requires Python. |
| Remaining UI | Some DOM, animation, drawing, file controls and lesson orchestration still use handwritten JavaScript. The new file capabilities have independent browser tests. Computer science remains planned. |

## Reproduce the checks

Use an absolute compiler path and set `WVL_PLAYWRIGHT` to a Playwright
module directory with Chromium and WebKit installed. The editor page
test also needs an esbuild executable. These are test tools only.
From the repository root, run the following commands.

```sh
export WVL_STDLIB="$PWD/stdlib"
export WVL=/absolute/path/to/rebuilt/wvl
export WVL_PLAYWRIGHT=/path/to/node_modules/playwright
export WVL_ESBUILD=/path/to/esbuild
python3 -B tools/frontier.py --wvl "$WVL" --start \
  browserFiles editor httpServer browserLaunch logoRuntime \
  exploreSource exploreLessons exploreServer exploreLaws
python3 -B tests/explore/distribution.py .artifacts/$VERSION/release
```

The distribution check takes two local release tarballs and a kit ZIP.
It rejects either teaching app in any of the three and checks that the
compiler retains its own Logo examples. Set `WVL_EXPLORE_ARCHIVE` to an
unused filename to retain the package from the [installation
test](../../tests/explore/package.py). That test builds only scratch
copies, installs offline and restricts the learner command to Node on PATH.
The full browser runner requires `WVL_PLAYWRIGHT`.

## Local evidence

The tested 0.1.0-local.4 archive at ee86feb was 211,603 bytes compressed.
It is a development artifact. No Explore release has been published.
Its SHA-256 was
`d2c940261634028fdd9e72ab221c09047b3a639d8f1b2d2e4a22e586d87b2fff`.

The [browser test](../../tests/explore/browser.cjs) originally caught a
selector resetting to Wasm when the user chose JavaScript. It now counts
actual Wasm instances and checks a distinct Wavelet input limit diagnostic.
Across 72 combinations, each browser and engine rejected the starting
program and accepted the solution on every lesson. The checks also cover
the six-step guide, hints, indentation, old saves, reloads, first-lesson program
round trips, matching PNGs and both versions of the industry lab.

A square written as eight commands passed on all three engines. Swapping
the turn and movement or choosing the wrong turtle failed.

A second tab refuses to overwrite a divergent draft it has observed.
It keeps the user's text and reports a conflict. A matching save is safe
to repeat. The final storage comparison and write are separate operations,
so simultaneous writes can still race.

The [interpreter comparison](../../tests/explore/logo/README.md) checked
8,921 actions, 4,002 segments and 48 final pen states on 42 runs. The
[application specs](../../lessons/explore/specifications) caught altered
randomness, scheduling, verdicts, saved data and MIME selection. Compile
failures separately exercise linear resource use. The application remains
open until it can retire the handwritten application code and pass all
gates on the port.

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
| `exploreBrowsers` | Run 12 lessons × 3 engines × 2 browsers, with positive and negative controls. Verify actual engine identity, visual output, file round trips, persistence and the separate industry lab. |
| `explorePackage` | Check generated artifacts against their Wavelet sources, test both compiler archives for exclusion, then repeat clean installation from the registry after publication. |

Prefer Python-style modules for CLI, server, curriculum, browser and Logo
code and `.py.lawspec` specifications. Generated JS and Wasm are expected.
Each handwritten platform adapter needs a reusable typed interface and an
explicit capability boundary. No application behavior may remain in a
handwritten JavaScript adapter, HTML script or Python build step at exit.
