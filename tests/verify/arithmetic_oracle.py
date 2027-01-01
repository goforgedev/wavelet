"""Emit a bounded signed arithmetic differential for the kernel test harness."""

from pathlib import Path
from random import Random


LOW = -(2**63)
HIGH = 2**63 - 1


def number(x: int) -> str:
    return "(-9223372036854775807-1)" if x == LOW else str(x)


def flag(value: bool) -> str:
    return "true" if value else "false"


def oracle():
    rng = Random(43)
    for _ in range(40):
        power = 1 << rng.randrange(1, 63)
        sample = rng.randrange(LOW, HIGH + 1)
        for x, y in (
            (sample, rng.randrange(LOW, HIGH + 1)),
            (sample, HIGH - abs(sample)),
            (-power, LOW + power - 1),
            (-power, LOW + power),
            (power, HIGH - power + 1),
            (power, HIGH - power),
        ):
            for subtract, v in ((False, x + y), (True, x - y)):
                wrapped = LOW + (v - LOW) % 2**64
                args = f"{number(x)}, {number(y)}, {flag(subtract)}"
                yield f"sumCase({args}, {number(wrapped)}, {flag(LOW <= v <= HIGH)})"

        k = rng.randrange(1, 2**32)
        for x, y in (
            (HIGH // k, k),
            (HIGH // k + 1, k),
            (-HIGH // k, k),
            (1, -power),
            (sample, k),
        ):
            v = x * y
            ok = LOW <= v <= HIGH
            args = f"{number(x)}, {number(y)}, {number(v if ok else 0)}"
            yield f"productCase({args}, {flag(ok)})"


def main():
    harness = Path(__file__).with_name("partition.rs.wvl").read_text()
    prefix, sep, _ = harness.partition("fn main()")
    checks = list(oracle())
    if not sep or len(checks) != 680:
        raise RuntimeError("missing harness or incorrect oracle count")
    print(prefix)
    # Bound the depth of each generated Boolean expression.
    batches = []
    for i in range(0, len(checks), 10):
        batches.append(f"batch{i}()")
        print(f"fn batch{i}() -> Bool needs {{ State }} {{")
        print(" &&\n".join(checks[i : i + 10]))
        print("}")
    print("fn main() -> Int needs { State } {")
    print("if", " &&\n".join(batches), "{42} else {0}")
    print("}")


if __name__ == "__main__":
    main()
