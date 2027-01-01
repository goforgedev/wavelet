# Reference inventory

Start with the [combined review](features.md). Edit [families.tsv](families.tsv)
and run `python3 tools/parity/features.py --write` to refresh it.
`python3 tools/frontier.py` verifies the dependency names, source list,
evidence paths and generated table on every run.

[Inventory](inventory.tsv) lists the source names used to plan Wavelet
work. It has three kinds of rows. A language row points to a grammar,
manual topic or example. A library row identifies a module, a public Go
package, or a name from the Unison base transcript. A method row gives a
Go+ receiver and operation. A name in this inventory has no coverage
credit. In particular, a package can contain many independent contracts.

The pinned inputs in [pins.json](pins.json) identify immutable Git trees.
[The extractor](../../../tools/parity/sources.py) rejects truncated GitHub
trees. The complete Rattle repository exceeds the API response limit, so
the extractor walks to the library and queries that subtree separately.
Run the following with GitHub CLI access from the repository root.

```sh
python3 tools/parity/sources.py --check
bash tests/library/inventory.sh .artifacts/reference-go /path/to/wvl
diff docs/beta13/go-stdlib.txt .artifacts/reference-go/go-stdlib.txt
diff docs/beta13/xgo-methods.tsv .artifacts/reference-go/xgo-methods.tsv
diff docs/beta13/xgo-other.tsv .artifacts/reference-go/xgo-other.tsv
python3 tools/frontier.py
```

| Input | Scope |
| --- | --- |
| [Blood](https://github.com/anomalyco/blood/tree/6cf9b95ccea5392d61a1a9df3d43ad2382a6389b/std) | Standard modules and guide topics. Test companions have separate roles. |
| [Rattle](https://github.com/anthropics/rattle/tree/3237c1496bb7566637d2bacf51c67d8c984d4e56/rattle/library) | Library source excluding third-party trees, language and trust references. |
| [Idris 2](https://github.com/idris-lang/Idris2/tree/8a3ddca5853fd8b7dadbb504eec6d277fef1dc31/libs) | Prelude, base, linear, network, contrib and test modules plus tutorial, application, reference, FFI and proof chapters. |
| [Lean 4](https://github.com/leanprover/lean4/tree/0360e8e4725ef0b44c469bdcc0ae0703706a0927/src) | Init, Std, Lean and dedicated syntax parsers. The elaborator and proof tooling themselves contribute to this count. |
| [Elixir](https://github.com/elixir-lang/elixir/tree/b884ab34b9d188fd3b7dbe20d6d935fc1097c083/lib) | Getting started, metaprogramming, Mix and OTP, references and library modules from Elixir, ExUnit, IEx, Logger, Mix and EEx. |
| [Wing](https://github.com/winglang/wing/tree/bedcb175ec26bff18ce80ce3f11221bd6f6da43f) | Phase, application, simulator and platform documentation and the cloud SDK resource modules. |
| [Erlang/OTP](https://github.com/erlang/otp/tree/550d7b7898706c7822362c42e7b93120c1d1f29a/lib) | OTP application Erlang source, runtime preloads and reference manual chapters. |
| [Unison](https://github.com/unisonweb/unison/blob/eb79dddcaf5c3902c6ab872d43323fe4c5213876/unison-src/transcripts-using-base/all-base-hashes.output.md) | Named declarations from the bundled base transcript and selected language tests and transcripts. This is a snapshot of base. |
| [Go](https://github.com/golang/go/tree/c19862e5f8415b4f24b189d065ed739517c548ba) | Go specification headings and public packages enumerated by the pinned macOS Arm64 toolchain. |
| [Go+ / XGo](https://github.com/goplus/xgo/tree/80e3d6a1446e7d7715b4aa66e08684463747df8b) | Language examples, reference docs, builtin, extension, test, query and template modules plus the checked string method registry. |

Rows include internal support code and aliases. They exclude third-party
ecosystems, some architecture-specific implementations, generated interfaces
and features absent from these selected upstream surfaces. Use this index
to find omissions and source material. Only a named acceptance check should
move an [implementation task](../frontier.json) into the checked set.

## Library execution evidence

[Module results](library-run.json) record a compiler digest, reference pins,
Go comparison counts and passing target programs. The
[operation table](library-coverage.tsv) joins those results to the explicit
bounds of 32 Go packages and 56 XGo methods. All 88 entries have partial
coverage. A comparison count applies to its entire module. Do not sum
repeated operations or interpret a target program as all the laws of a
module running on that backend.

Run from the repository root with a rebuilt compiler and the required
[target toolchains](../../targets.md). Keep the compiler unchanged for
the entire run. The updater also accepts concatenated successful logs
from all six groups of the same checkout and compiler.

```sh
bash tests/library/check.sh "$WVL" > library.log 2>&1 &&
  python3 -B tools/parity/library.py --log library.log --wvl "$WVL"
python3 -B tools/parity/library.py
python3 -B tests/library/evidence.py
```

Without a log the command checks the table against the saved measurements,
inventory and reference pins. It does not run the library or verify the
origin of a supplied log. An upstream revision change requires a new run
and review of the mapping and limits.
