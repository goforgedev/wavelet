# Explore draft and progress storage

`ExploreStorage` is a Wavelet library for the lesson picker, editor and
progress page. These sources build separately from the pilot site. The
existing pilot can still read records after the Wavelet editor saves them.

From the repository root, use a fresh output directory and Bash.

```bash
out=$(mktemp -d)
src=lessons/explore
wvl web ExploreStorage "$src/course.rs.wvl" "$src/browser"/*.wvl \
  stdlib/encoding/{byte_view,json_stream,json_object,json_write}.rs.wvl \
  -o "$out/storage.mjs"
cp "$src/browser/raw-storage.mjs" "$out/"
```

Serve both modules on the pilot origin. Map the bare import before loading
any modules. Adjust the URLs to match the page's base URL.

```html
<script type="importmap">
{"imports":{"wavelet-browser/raw-storage.mjs":"./raw-storage.mjs"}}
</script>
```

A Wavelet app can include the same sources and import `ExploreStorage` and
`ExploreDraft.Draft`. An ES app can use `import * as S from "./storage.mjs"`.
Pass Wavelet integers as BigInt and convert them with Number at UI boundaries.

- Call `S.openDraft(i, starter, custom)` when the lesson opens. For a custom
  program set `custom` to true and pass the program as `starter`. Access
  fields with `S.codeOf(draft)`, `S.inkOf(draft)` and `S.widthOf(draft)`.
- Call `S.saveDraft(i, code, ink, width, custom)` on edits and style changes.
  Custom programs bypass storage. A false return leaves the editor in charge
  of the unsaved draft.
- Call `S.markDone(i)` after a passing trial. Show a persistence warning on
  false. Use `S.isDone(i)` for each card and `S.totalDone()` for the header.

The typed [raw host](raw_storage.rs.wvl) grants access to untagged local
storage strings on this origin. Import it only in trusted browser code.
BrowserStorage uses a namespace and a type tag on disk. The pilot predates
those tags. Wavelet selects the same `explore.draft.<slug>` and
`explore.done.<slug>` keys from Course and preserves the JSON field names
and literal `yes`. Reads never rewrite the original values. No second copy
can go stale.

Draft records are limited to 1 MiB of UTF-8 and 16 unique top-level fields.
The lesson number must match the selected card and code must be a string.
Unknown pen values fall back to rainbow and width 3 independently. An empty
string is a valid draft. Denied or missing storage returns the starter and
no saved completion.

Run the Chrome and WebKit checks with Playwright installed separately.

```bash
WVL_PLAYWRIGHT=/path/to/node_modules/playwright \
  bash tests/explore/storage/check.sh /path/to/wvl
```

The checks read all 24 fixture keys and verify old and new data after reload.
They exercise quota exhaustion and denied access through injected browser
exceptions. Five Python-style laws exercise the production decoder and
encoder. A temporary mutant always writes `"fixed"`. A concrete replay
shows how that corrupts a blank Flower draft and passes on the real encoder.
