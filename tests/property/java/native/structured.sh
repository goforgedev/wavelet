#!/usr/bin/env bash
set -euo pipefail
wvl=$(command -v "${1:?compiler}")
case "$wvl" in /*) ;; *) wvl="$PWD/$wvl";; esac
d=$(cd "$(dirname "$0")/../../direct" && pwd)
tmp=$(mktemp -d)
trap 'rm -rf "$tmp"' EXIT
cd "$tmp"
unset WVL_COUNT WVL_CASE WVL_REPLAY WVL_SEED WVL_LAW
export WVL_REFERENCE="$tmp/missing"
cp "$d"/{list,point,bounds}.lawspec .
jvm=$(command -v java)
cat >Impl.java <<'JAVA'
record Point(int x, int y) {}
record Box(Point first, Point last, int depth) {}
class Impl {
    static int left(Box b) { return b.first().x(); }
    static int first(Point p) { return p.x(); }
    static int size(java.util.List<Integer> xs) { return xs.size(); }
}
JAVA
compile() {
    javac -proc:none -cp "$cp" ./*.java
}
run() {
    local status=0
    PATH=/nonexistent WVL_LAW=lawCase1 WVL_CHECK=/missing \
        "$jvm" --enable-native-access=ALL-UNNAMED -cp "$cp" NativeLawCheck \
        >report 2>&1 || status=$?
    if [[ $status != "$1" ]] || ! grep -F "$2" report; then
        cat report >&2
        exit 1
    fi
}
for domain in list point bounds; do
    "$wvl" spec hegel "$domain.lawspec" --target java \
        --bindings Impl.java --seed 42 --count 128 -o "$domain"
    test ! -e "$domain/model.mjs"
    test ! -e "$domain/check.mjs"
    cd "$domain"
    mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:build-classpath \
        -Dmdep.outputFile=classpath
    cp=".:$(cat classpath)"
    compile
    run 0 'passed=128'
    if [[ $domain == point ]]; then
        sed 's/return p.x()/return p.y()/' ../Impl.java >Impl.java
        example='[0,1]'
    elif [[ $domain == bounds ]]; then
        sed 's/b.first()/b.last()/' ../Impl.java >Impl.java
        example='[0,0,1,0,0]'
    else
        sed 's/return xs.size()/return xs.size() < 2 ? xs.size() : 0/' \
            ../Impl.java >Impl.java
        example='[0,0]'
    fi
    compile
    run 1 "WVL_CASE=$example"
    blob=$(sed -n 's/^reproduction blob: //p' report)
    test -n "$blob"
    WVL_REPLAY="$blob" WVL_SEED=7331 run 1 "WVL_CASE=$example"
    WVL_CASE="$example" run 1 "WVL_CASE=$example"
    for invalid in '[1,true]' '[1,]' '[0, 1]' '[01,1]' '[0,2147483648]'; do
        WVL_CASE="$invalid" run 3 'infrastructure error'
    done
    if [[ $domain != list ]]; then
        WVL_CASE='[0]' run 3 'infrastructure error'
        sed 's/int x, int y/int y, int x/' ../Impl.java >Impl.java
        compile
        run 3 'infrastructure error'
    fi
    cd ..
done
sed 's/y :: Int32/y :: Int64/' point.lawspec >invalid.lawspec
if "$wvl" spec hegel invalid.lawspec --target java --bindings Impl.java -o refuse; then
    exit 1
fi
test ! -e refuse
echo 'Direct JVM list and record draws, shrinking, typed replay and shape errors passed'
