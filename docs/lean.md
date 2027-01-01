# Independent replay of Wavelet proof terms

Run `bash tests/verify/lean/check.sh /absolute/path/to/wvl` from the repository
root. The test uses a compiler with `kernelcheck`, Python 3 and local Lean
tools. It selects the installed Elan Lean 4.37.1 directory if present.
Set `LEAN4_BIN` to another bin directory containing `lean`, `leanchecker`,
`leanexport` and `nanoda_bin`. This run used Nanoda 0.4.31. The test needs
no package download.

## What is linked

The [gate](../tests/verify/lean/check.py) replays the archived receipt for
[vector append](../examples/kernel/append.json) and
[Boolean involution](../examples/kernel/involution.json). A fresh four-term
Wavelet receipt adds transport of a Boolean vector across an explicit length
equality and a universe judgment. Each input contributes its term and type
digest. The [translator](../tests/verify/lean/translate.py) recomputes both
before emitting closed Lean declarations from the checked trees.

The translation resolves de Bruijn indices, translates `U n` to `Type n`,
uses an indexed [WVec](../tests/verify/lean/Indexed.lean) inductive, and emits
Lean recursors and `Eq.ndrec`. A case tactic independently constructs the
translated involution goal. A [consumer](../tests/verify/lean/Uses.lean)
proves the length of the translated append and transport outputs by
structural recursion, induction and rewriting. The transport equality is
a bound argument. No global axiom supplies it.

Lean checks source, then `leanchecker` replays the three compiled modules.
The exporter collects the requested declarations and their dependencies.
Both the Lean kernel and Nanoda check that export. The Nanoda configuration
permits natural number literals and no axioms. The independent checker saw
74 declarations in the tested toolchain.

## Controls and scope

- The gate checks the exact reviewed source and translated text digests in
  [inputs.json](../tests/verify/lean/inputs.json). A legitimate change needs
  review of the source, generated declaration and affected pins. Within a
  run, the gate also detects changed imported objects and exported bytes.
- A false equality, bad universe, unbound recursion, stale Wavelet receipt,
  changed input digest and unsupported constructor must fail. Both export
  checkers reject replacing the involution proof with a universe. Nanoda
  must also reject a Lean proof that depends on an invented axiom.
- This is a checked interpretation of the pinned fragment, with equality
  interpreted in Lean's Prop. The translation and fixture selection are
  trusted. The checks do not establish an equivalence of type theories,
  implement general proof search in Wavelet or verify every kernel
  constructor. The Lean tactics and external replay run in the test gate.
