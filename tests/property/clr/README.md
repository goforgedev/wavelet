# Hegel for C#

## Direct scalar properties

See the [native example](direct/) to test C# methods inside the CLR.

## Run an external Wavelet checker

[ClrHegel](../../../tools/property/clr.rs.wvl) generates a .NET 10 console project with [Hegel for C#](https://hegel.dev/csharp/) from NuGet. Use a .NET 10 SDK with access to Hegel 0.4.11 through NuGet or a populated package cache.

```sh
out=$(mktemp -d)
src=tools/property/clr.rs.wvl
wvl run --entry ClrHegel.manifest "$src" > "$out/HegelTest.csproj"
wvl run --entry ClrHegel.main "$src" > "$out/Program.cs"
dotnet build "$out/HegelTest.csproj" -c Release
export WVL_CHECK=/absolute/path/to/compiled-checker
dotnet "$out/bin/Release/net10.0/HegelTest.dll"
```

`Property.Test` draws signed Int32 values from `Generators.Integers()` and passes each to the executable in `WVL_CASE`. The executable returns 0 on success, 1 for a counterexample and 2 to discard the input. Other exits or launch errors fail the run separately. The adapter exits 0 for a passing campaign, 1 for a falsified property and 3 for infrastructure or Hegel health-check errors.

`WVL_SEED` defaults to 42 and `WVL_COUNT` to 100. The example database is disabled. Hegel prints a reproduction token on failure. To replay a minimized input directly, use `WVL_CASE=7 "$WVL_CHECK"`.

Run `bash tests/property/clr/check.sh /absolute/path/to/wvl` to exercise discards, shrinking, a failed filtering health check and checker infrastructure failure. Pass two more absolute paths to test a passing checker and a checker that fails for values at least 7.
