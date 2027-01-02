# LittleLogo lesson runtime

Run `bash tests/explore/logo.sh /absolute/path/to/wvl` from the root.
The original integer grammar example must still return 42. The second
check builds a separate classroom dialect with the same parser library
and browser floating-point primitives.

```sh
wvl web LogoAPI stdlib/browser/browser.rs.wvl \
  stdlib/parsing/grammar{,_source}.rs.wvl \
  stdlib/languages/{logo,turtle,logo_api}.rs.wvl -o /tmp/logo.mjs
node tests/explore/logo/compare.mjs /tmp/logo.mjs
```

The Wavelet evaluator runs as an ES module. The differential check uses
the pilot JS and Wasm engines as two independent execution paths through
the pilot parser. It also checks the recorded JSON actions and scenes.
It never regenerates fixtures. There are 12 original examples and 30
draft/answer runs, including random walks with seeds 1 through 4.
The test compares every scheduled action, turtle ID, value and source
line. The scene check uses millionths for coordinates and angles, plus
exact stroke colors, widths and final pen states.

The public wrapper accepts `execute(grammar(), text, seed, budget)`.
The seed and budget are JS BigInts. Test `error(trace)` before taking
the result as complete. Offset `at(trace)` and action spans use zero-based
Unicode code points. Rows are one-based. `executeUntil` also takes a
predicate of the remaining fuel. Returning true stops evaluation.
Cancellation is synchronous and cooperative during evaluation. It
does not interrupt parsing or wake a blocked browser event loop.

## Limits

Source is bounded to 2,048 code points. Fuel is bounded to 80,000 visits
to commands and expression nodes. Recursion is limited to 96 calls and
output to 20,000 scheduled actions. A step limit may trigger sooner than
in either pilot engine. Numbers and remainder quotients are bounded to
one billion in magnitude. The regular polygon contract checks the taught
shape of the definition and its precondition. It does not prove arbitrary
postconditions.

Use nonempty bodies, one or more arguments per user-defined call,
nonempty lists, unquoted color names and digits on both sides of a
decimal point. A user-defined word in a skipped branch can escape
validation. Matching the tested corpus leaves these dialect differences
and a native Wavelet Wasm execution path open.
