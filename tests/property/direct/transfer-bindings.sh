# Shared direct host bindings for two lists inside a record.
cat > Adapter.java <<'JAVA'
record Rows(java.util.List<Integer> ids) {}
record Transfer(Rows prior, Rows finalRows) {}
public class Adapter {
    static int width(Transfer b) {
        if (b.prior().ids().size() > b.finalRows().ids().size())
            throw new AssertionError("late guard");
        return b.finalRows().ids().size();
    }
}
JAVA
cat > Adapter.cs <<'CS'
public record Rows(int[] ids);
public record Transfer(Rows prior, Rows finalRows);
public static class Adapter {
    public static int width(Transfer b) {
        if (b.prior.ids.Length > b.finalRows.ids.Length)
            throw new System.Exception("late guard");
        return b.finalRows.ids.Length;
    }
}
CS
cat > Adapter.go <<'GO'
package main
type Rows struct {ids []int32}
type Transfer struct {prior Rows; finalRows Rows}
func width(b Transfer) int32 {
    if len(b.prior.ids) > len(b.finalRows.ids) { panic("late guard") }
    return int32(len(b.finalRows.ids))
}
GO
cat > Adapter.py <<'PY'
from dataclasses import dataclass
@dataclass
class Rows:
    ids: list[int]
@dataclass
class Transfer:
    prior: Rows
    finalRows: Rows
def width(b):
    assert len(b.prior.ids) <= len(b.finalRows.ids), "late guard"
    return len(b.finalRows.ids)
PY
cat > Adapter.rs <<'RS'
#![allow(non_snake_case)]
pub struct Rows { pub ids: Vec<i32> }
pub struct Transfer { pub prior: Rows, pub finalRows: Rows }
pub fn width(b: Transfer) -> i32 {
    assert!(b.prior.ids.len() <= b.finalRows.ids.len(), "late guard");
    b.finalRows.ids.len() as i32
}
RS
