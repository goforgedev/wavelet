# Wavelet Explore

A separate local learning site. The installed package needs Node 26 or later.
The browser runs the lessons locally. There are no runtime npm dependencies.

## Run a local build

From this directory, use Node 26 and the compiler rebuilt from this checkout.

~~~sh
npm run build
npm test
node build/site_entry.mjs --serve --open
~~~

If necessary, set WVL to the absolute path of the rebuilt compiler. The build
compiles the Wavelet curriculum and the adjacent contention lesson before
packaging. Run npm pack in this directory to produce an installable archive.

After installing the archive, use the independent command.

~~~sh
wvl-explore --serve
wvl-explore --serve --port 4174 --open
~~~

The default port is 4173. The server prints its loopback URL. Port 0
requests an available port. Use Ctrl+C to stop. Keep the port stable to
keep the same browser storage for drafts and completed challenges.

## Tracks

- Logo starts with a corner and progresses to procedures, lists, decisions,
  recursion, random walks, multiple turtles and the return-home contract.
  Open the lesson guide to learn the commands. The checker compares
  emitted actions with a goal, including turn direction, turtle and order.
  Equivalent code can pass. A different route to the same picture can fail.
  The random walk uses four repeatable seeds for checking.
- Industry problems starts with the Alice and Bob connection pool lab.
  Its three compiled LawSpec properties cover 256 slot numbers each.
- Computer science is planned.

Choose **Wavelet (preview)** in the editor to try the new interpreter.
It compiles to JavaScript and accepts up to 2,048 code points per program.
The older JavaScript and WebAssembly engines remain available. Tab and
Shift+Tab change indentation. Escape followed by Tab leaves the editor.
Drafts and completed challenges reuse the original same-origin keys.
If another tab has saved a different draft, the editor keeps your text
and shows a warning. Use Save to download a copy before reloading.
The check detects observed changes. Browser storage cannot make the
final comparison and write atomic across all tabs.

The Logo editor and its JS and Wasm teaching engines are adapted from the
Wavelet 0.23 Explorations page. The original embedded font licenses remain
in site/turtle.html. Course text and action matching are compiled from
course.rs.wvl. The argument parser, routes, trial state and server policies use Wavelet.
The shared Node adapter binds sockets and reads packaged files. The
browser still uses handwritten controls. Opening a browser requires
`--open`.
This package makes no change to the wvl command or its compiler package.

## Reference behavior

The fixtures directory holds the starting code, one solution, ordered
turtle actions, drawn segments and final pen states for each lesson.
Angles and coordinates use millionths. Each walk seed has a separate
record. The progress file records the keys and values of completed lessons
from the first browser version. Preserve these while migrating the site.

Use `npm test` after building. Run `node fixtures.mjs --record` only when
intentionally replacing the reference after inspecting both engines.
The browser test at `tests/explore/browser.cjs` in the Wavelet repository
also checks actual engine selection, reloads, downloads and the lab.
Fixtures and test runners are excluded from the learner's npm archive.
