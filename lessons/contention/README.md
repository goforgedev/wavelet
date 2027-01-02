# Alice, Bob and one connection

Alice needs to add 7 to a counter. Bob needs to add 11. Both must borrow
the same connection. Alice returns it, but her acknowledgement gets lost.
She retries the return just as Bob starts work.

**Should the pool accept Alice's second return?** Both tickets say slot 0.
What else must the pool remember?

## Try the interactive lesson

[Open the local page](build/index.html) after building it once. From the
repository root, use Python 3 and Wavelet beta.15 or a compatible compiler.

```sh
python3 lessons/contention/build.py /path/to/wvl
open lessons/contention/build/index.html
```

The compiler path is optional if the right version of `wvl` is on PATH.
The single HTML file works offline. Rebuild after changing any source.
The build generates Wavelet from the three LawSpec properties and compiles
two copies of the pool in a temporary directory. Only one copy has a
deliberately weakened generation check. The library on disk stays intact.

Step to Bob’s checkout. Predict what happens when Alice retries. Run the
laws, switch on **Ignore ticket generations**, and run the laws again.
Select any property to read its source. The browser checks all 256 slots
per law. The command below samples slots with a repeatable seed instead.

## Run the program

From the Wavelet repository root with beta.15, run

```sh
lesson=lessons/contention
pool=stdlib/resources/pool.rs.wvl
protocol=stdlib/resources/pool_protocol.rs.wvl
wvl exec Contention.main "$protocol" "$pool" "$lesson/contention.py.wvl"
```

Expect `18`. The [program](contention.py.wvl) uses a live, one-slot
ResourcePool. The counter is a number passed between steps. The schedule
is deliberate so you can reproduce the bug without a database or threads.

| What happens | Pool response | Who holds slot 0 now? |
| --- | --- | --- |
| Alice checks out slot 0 and adds 7 | granted | Alice, generation 1 |
| Bob tries before Alice finishes | busy | Alice, generation 1 |
| Alice returns her ticket | returned | Nobody |
| Bob retries | granted | Bob, generation 2 |
| Alice repeats her return | stale | Bob, generation 2 |
| Bob checks his ticket and adds 11 | live | Bob, generation 2 |
| Bob returns it and the pool shuts down | closed | Nobody |

The slot number identifies a place. The generation identifies a particular
stay. Accepting the old ticket would let someone else borrow the connection
while Bob is still using it.

## What protects Bob?

Wavelet checks at compile time that a pool owner is used once. Each call
consumes the owner and gives the next step its successor. Try using
`pool` instead of `free` in the retry inside `bobTries`. That would reuse an
owner already consumed by `release`.

Tickets can be copied. The pool checks them at runtime. In `bobStarts`,
`old` belongs to Alice and `ticket` belongs to Bob. The delayed return is
legal to attempt. The pool must reject it and keep Bob's ticket live.

## Test the rule

Read the [three properties](contention.py.lawspec) and run them with the
same shell variables. Each indented `let` block reads from top to bottom.

```sh
wvl spec test "$lesson/contention.py.lawspec" --target js \
  --engine standalone --seed 42 --count 512 \
  --bindings tests/resources/pool/bindings.rs.wvl \
  --bindings "$pool" --bindings "$protocol"
```

The bindings replay each schedule with a logical pool identity and the same
slot decisions as the live program. Trials vary the slot. The third law
changes the schedule by starting shutdown while Bob is still working.

For a counterexample, change `giveBack bob old` to `giveBack bob current`
in a copy of the second law. Predict the return status and held count
before running it. Bob's current ticket really can release the slot, so
the law should fail. That is why checking only the final sum would miss
an important part of the story.
