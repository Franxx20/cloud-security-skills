# Go: running tests and writing the regression test

Commands were checked against `go help testflag` and run with Go 1.27. Use the Go version in `go.mod` and CI where possible; read the workflow file for the exact command.

## Running tests

| Goal | Command |
|---|---|
| One test | `go test ./pkg/orders -run '^TestOrderTotal$' -count=1 -race` |
| One subtest | `go test ./pkg/orders -run '^TestOrderTotal$/empty_cart' -count=1` |
| Verbose, shows what ran | add `-v` |
| Whole module | `go test ./... -count=1 -race` |
| Stop at first failure | add `-failfast` |
| Randomise order | add `-shuffle=on` (prints the seed; reuse it with `-shuffle=N`) |
| Vet | `go vet ./...` |

- `-run` takes a regular expression and is unanchored: `-run TestOrder` also matches `TestOrderTotal`. Anchor with `^...$`. A slash splits the pattern into levels (test, then subtest); spaces in subtest names appear as underscores.
- `-count=1` disables the test result cache. Without it a cached `ok (cached)` can hide a changed environment.
- `-race` enables the race detector and is supported only on some platforms (`go help build` lists them). It slows tests; use it for the reproduction of concurrency defects and in the final run if CI does.
- A `-run` pattern that matches nothing still exits 0 with `[no tests to run]`. Check the output shows the test ran (`-v`).
- `-skip regexp` exists in current Go; do not use it to hide a failing test.

## Table-driven test shape

```go
func TestOrderTotal(t *testing.T) {
	tests := []struct {
		name  string
		items []int
		want  int
	}{
		{name: "empty cart", items: nil, want: 0}, // the reported defect
		{name: "single item", items: []int{5}, want: 5},
		{name: "cancels out", items: []int{5, -5}, want: 0},
	}
	for _, tc := range tests {
		t.Run(tc.name, func(t *testing.T) {
			got := OrderTotal(tc.items)
			if got != tc.want {
				t.Fatalf("OrderTotal(%v) = %d, want %d", tc.items, got, tc.want)
			}
		})
	}
}
```

- Put the case that reproduces the report first, with a descriptive `name`.
- Include inputs and both `got` and `want` in the failure message.
- For expected errors compare with `errors.Is` or `errors.As`, not string matching.
- Use `t.TempDir()` for files and `t.Setenv` for environment. Use `t.Cleanup` for teardown.
- With `t.Parallel()` in subtests, the loop variable semantics depend on the Go version in `go.mod`; capture it explicitly if the module targets older Go.

## Red for the wrong reason

- Build failure (`undefined`, `imported and not used`, type mismatch): the run reports `FAIL ... [build failed]`, not a test failure. The test did not run.
- `-run` pattern matches nothing: output is `ok ... [no tests to run]`. Looks green, proves nothing.
- Cached result: `ok (cached)`. Rerun with `-count=1`.
- Wrong package or directory: the test lives in a package that is not the one that changed, or a `_test` external package cannot see unexported identifiers.
- Panic from a nil map, nil pointer or index in the test setup rather than in the code under test: read the stack for the frame that is yours.
- Build tags or `//go:build` constraints exclude the file locally but not in CI (or the reverse).
- Test depends on order, shared package-level state or the wall clock: run alone, in the package, and with `-shuffle=on`.
- A fake or mock that returns the buggy value; the test passes for the wrong reason.
- Data race failures from `-race` in unrelated tests: show they fail without your change before reporting them separately.

## Concurrency defects

Reproduce with `-race` and repeated runs (`-count=20`), then fix the synchronisation (mutex, channel ownership, `sync.Once`, context cancellation). Do not add `time.Sleep` to hide the ordering.

## Checks after the fix

`go vet ./...`, plus whatever the project configures in CI (for example `gofmt -l .`, `staticcheck`, `golangci-lint`). Read the CI file; do not introduce a tool the project does not use.
