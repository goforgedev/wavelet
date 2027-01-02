# Edit a lesson draft

[LessonEditor](../examples/browser/editor/demo.rs.wvl) keeps one native
textarea alive for each mount. The label and instructions describe how to
indent, outdent and move focus out of the editor. The lesson is an isolated
example. The existing Explore pilot still uses its own controls.

Run these commands from a Wavelet checkout with esbuild on PATH or
WVL_ESBUILD set to its executable. The example uses esbuild 0.28.2.

```bash
out=$(mktemp -d)
export WVL_STDLIB="$PWD/stdlib"
lib=stdlib/editor
wvl run "$lib/editor_bridge.rs.wvl" >"$out/selection.mjs"
wvl page LessonEditor examples/browser/editor/demo.rs.wvl \
    "$lib"/{editor,editor_dom,editor_host}.rs.wvl \
    stdlib/text/{parts,replace,list,search}.rs.wvl \
    --dependency "wavelet-textarea=$out/selection.mjs" -o "$out/lesson.html"
wvl preview "$out/lesson.html"
```

## Reuse the editor

[Editor](../stdlib/editor/editor.rs.wvl) is a pure state machine. Pass
`start(text)` to `select(state, anchor, caret)`. Both scalar offsets are
clamped to the text. The caret can be before the anchor. Use
`replace(state, text)` for programmatic paste, `indent(state, false)` for
Tab and `indent(state, true)` for Shift+Tab. A collapsed Tab inserts two
spaces. A range indents all lines it touches, excluding a line starting at
its exclusive end. Outdent strips one tab or up to two spaces per line.
The starter and replacement text normalize CRLF and CR to LF.

`State_page(state)` contains the source, anchor and caret. Undo and redo
retain at most 64 snapshots, one per text change. Moving a selection
leaves history intact. During composition the IME owns the draft until
the final LF-normalized value reaches `endComposition`.

[EditorDOM](../stdlib/editor/editor_dom.rs.wvl) takes a session from
`openEditor(text)`. Call `attach(id, session)` once after mounting a
labeled textarea and again when replacing the document. Pass the
matching events to `handle(session, id, kind, value)` synchronously.
Use the returned session in your model. Keep the same textarea during
rendering so the browser owns native grapheme and word navigation,
selection, clipboard and input methods. Provide a visible hint that
Escape followed by Tab resumes normal focus navigation.

The [typed bridge](../stdlib/editor/editor_host.rs.wvl) converts between
UTF-16 and scalar offsets and sets native ranges. It requires the focused
editable textarea in the document. The binding checks its exact handle.
External JS dependencies execute with browser authority. Review the
[adapter](../stdlib/editor/editor_bridge.rs.wvl) before bundling it.

## Reproduce the checks

```bash
export WVL_PLAYWRIGHT=/absolute/path/to/node_modules/playwright
bash tests/browser/editor/check.sh /path/to/wvl
```

The [five laws](../tests/browser/editor/edit.py.lawspec) run against the
real module in JS and Chromium. Two use generated values. A mutation
swaps selection endpoints and must fail the backward selection law.
Playwright exercises both Chromium and WebKit. Both replay synthetic
composition events. Chromium also checks actual IME updates through the
DevTools protocol and a trusted keyboard paste using a test clipboard
value. System IME candidate windows and mobile keyboards remain untested.
