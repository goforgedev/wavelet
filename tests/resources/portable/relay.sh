# Three extra tail sites bring the chain to nine receiver bodies.
sed '/^fn main(/,/^}$/s/, held)/, one)/' \
    "$base/manual.rs.wvl" >"$work/manual-long.rs.wvl"
cat >>"$work/manual-long.rs.wvl" <<'LOGIC'
fn one(o:Owner,r:Report)->Int needs {State}{inspectState(o,two)}
fn two(o:Owner,r:Report)->Int needs {State}{inspectState(o,three)}
fn three(o:Owner,r:Report)->Int needs {State}{inspectState(o,held)}
LOGIC
