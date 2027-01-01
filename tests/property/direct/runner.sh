#!/usr/bin/env bash
# Use the native toolchain to build, then let callers run without Node.
native_runner() {
    local engine=$1 cp
    case "$engine" in
        rust)
            cargo build --quiet
            run=("$CARGO_TARGET_DIR/debug/wavelet-hegel") ;;
        python) run=("$PYTHON" -B runner.py) ;;
        go)
            go test -mod=readonly -c -o check .
            run=(./check -test.v) ;;
        clr)
            dotnet build -c Release > build.log || { cat build.log; exit 1; }
            run=("$(command -v dotnet)" bin/Release/net10.0/HegelTest.dll) ;;
        java)
            mvn -q -B org.apache.maven.plugins:maven-dependency-plugin:3.8.1:build-classpath \
                -Dmdep.outputFile=classpath
            cp=".:$(cat classpath)"
            javac -proc:none -cp "$cp" ./*.java
            run=("$(command -v java)" --enable-native-access=ALL-UNNAMED \
                -cp "$cp" NativeLawCheck) ;;
        *) exit 1 ;;
    esac
}
