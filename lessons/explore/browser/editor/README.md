# Connect an existing lesson textarea

Compile the [Wavelet event handler](editor.rs.wvl) and copy its [ES
adapter](hook.mjs) next to the generated module. Run from the source root.

```bash
out=$(mktemp -d)
lib=lessons/explore/browser/editor
export WVL_STDLIB="$PWD/stdlib"
wvl web ExploreEditor "$lib/editor.rs.wvl" stdlib/editor/editor.rs.wvl \
  stdlib/text/{parts,replace,list,search}.rs.wvl -o "$out/editor.mjs"
cp "$lib/hook.mjs" "$out/"
export WVL_PLAYWRIGHT=/absolute/path/to/node_modules/playwright
node "$lib/smoke.cjs" "$out"
```

Serve both modules together. On the existing page, leave scroll handling
alone and remove the old input and keyboard listeners. After mounting
the textarea, connect it once.

```js
import { connectEditor } from './hook.mjs'

const draft = connectEditor(document.querySelector('#code'), editorInput, run)
```

The hook invokes `editorInput()` for committed changes. During composition
the browser owns the pre-edit text. Ctrl or Cmd plus Enter calls `run()`.
Tab and Shift+Tab indent and outdent. Tell users that Escape followed by
Tab resumes focus navigation. Undo here restores text and selection.
The existing drawing undo action has a separate history.

Call `draft.reset()` immediately after assigning a new document to the
textarea, for example when loading a lesson. Call `draft.dispose()` before
replacing the element. The adapter reads and writes native UTF-16 ranges
and respects the input's length limit. The Wavelet handler decides which
keys to capture and applies edits through the standard library.
