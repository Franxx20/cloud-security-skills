# Go pitfalls and safe alternatives

Flag a pattern when untrusted data can reach it, or when it is unsafe regardless of input (marked "always").

## Contents

1. Process execution
2. SQL and templates
3. Paths, files and archives
4. HTTP clients and servers
5. TLS and cryptography
6. Errors and panics
7. Concurrency
8. Numbers and memory
9. Deserialization
10. Optional tools

## 1. Process execution

| Flag | Why | Safe alternative |
|---|---|---|
| `exec.Command("sh", "-c", s)` or `"bash","-c"` with any interpolated data | Shell parses metacharacters | `exec.Command(prog, arg1, arg2)` with a fixed program and separate arguments; allow-list values; `--` before positional user data |
| User-controlled program name or leading `-` in an argument | Option injection | Fixed binary, validation |
| `exec.Command` with a bare name resolved through `PATH` in a privileged context | Binary planting through `PATH` | Absolute path, or `exec.LookPath` with explicit checks (note the standard library refuses to run a program found in the current directory and returns `exec.ErrDot`; do not work around it) |
| No timeout on child processes | Hang | `exec.CommandContext` with `context.WithTimeout` |

## 2. SQL and templates

| Flag | Why | Safe alternative |
|---|---|---|
| `db.Query(fmt.Sprintf("... %s", x))`, string concatenation into SQL | SQL injection | `db.QueryContext(ctx, "... WHERE id = $1", x)` (placeholder syntax is driver specific: `$1`, `?`, `@name`); prepared statements; query builders that bind parameters |
| Dynamic identifiers or `ORDER BY` from input | Cannot be bound | Allow-list map from input to column names |
| `text/template` producing HTML | No contextual escaping | `html/template`, which escapes by context |
| `template.HTML(x)`, `template.JS(x)`, `template.URL(x)` conversions of untrusted data | Defeats `html/template` escaping | Pass plain strings; sanitize with a maintained HTML sanitizer if rich text is required |
| User input used as template text (`template.New("x").Parse(userInput)`) | Template injection (data and method exposure) | Fixed templates; user data only as values |
| Ignoring `rows.Err()` after iteration; not closing `rows` | Truncated results treated as complete; leaked connections | Check `rows.Err()`; `defer rows.Close()` |

## 3. Paths, files and archives

| Flag | Why | Safe alternative |
|---|---|---|
| `filepath.Join(base, userInput)` then open | `Join` cleans the path, so `..` still escapes `base`; absolute-looking input is not rejected as such | Validate with `filepath.IsLocal` (Go 1.20) before joining; better, use `os.OpenRoot(base)` / `os.OpenInRoot` (Go 1.24), which keep access inside the directory including through symlinks (the Go blog on `os.Root` describes the limits, for example mount points) |
| `http.Dir(".")` or `http.FileServer` over a broad directory; serving dotfiles | Unintended file exposure | Serve a dedicated directory; review what it contains |
| `archive/zip` and `archive/tar` extraction using entry names directly | Zip-slip: names with `..` or absolute paths | Validate each name (`filepath.IsLocal`) before creating files; cap sizes with `io.LimitReader` |
| `os.WriteFile(path, data, 0o666)` or world-readable key files | Over-broad permissions | `0o600` for secrets |
| `ioutil.TempFile` patterns with predictable names | Race, symlink | `os.CreateTemp`, `os.MkdirTemp` |

## 4. HTTP clients and servers

| Flag | Why | Safe alternative |
|---|---|---|
| `http.Get`, `http.Post`, `http.DefaultClient`, `&http.Client{}` | The zero `Timeout` means no timeout, so a stalled peer hangs the goroutine | `&http.Client{Timeout: 10 * time.Second}`, or `http.NewRequestWithContext(ctx, ...)` with a deadline |
| `http.ListenAndServe(addr, h)` or `http.Server{}` without timeouts | Slowloris and idle-connection exhaustion | Set `ReadHeaderTimeout`, `ReadTimeout`, `WriteTimeout`, `IdleTimeout`, and `MaxHeaderBytes` as appropriate |
| Reading `r.Body` without a cap | Memory exhaustion | `http.MaxBytesReader(w, r.Body, limit)` |
| Not closing `resp.Body`, or not draining it before reuse | Leaked connections | `defer resp.Body.Close()` after checking the error |
| Following redirects to user-controlled URLs (default up to 10) | SSRF through redirect | `CheckRedirect` that re-validates, or disable redirects; validate the connected IP (for example in a `net.Dialer` `Control` function) to resist DNS rebinding |
| `http.Redirect(w, r, r.URL.Query().Get("next"), ...)` | Open redirect | Allow-list relative paths or known hosts |
| Handlers registered on a mux without the auth middleware; method checks missing | Authorization bypass | Wrap the router once; check methods; review each route |
| `Access-Control-Allow-Origin: *` combined with credentials; reflecting `Origin` | CORS misconfiguration | Explicit origin allow-list |
| Cookies without `Secure`, `HttpOnly`, `SameSite` | Theft, CSRF | Set the fields |
| `http.Error(w, err.Error(), 500)` | Leaks internals | Generic message, log details server-side |
| Trusting `X-Forwarded-For` or `X-Real-IP` | Spoofable | Trust only from known proxies |

## 5. TLS and cryptography

| Flag | Why | Safe alternative |
|---|---|---|
| `tls.Config{InsecureSkipVerify: true}` (always, outside tests) | Disables certificate and hostname verification | Default verification; `RootCAs` for private CAs; `ServerName` when needed |
| `tls.Config` with no `MinVersion` | Relies on defaults that changed across Go versions | Set `MinVersion: tls.VersionTLS12` (or 1.3) explicitly |
| `math/rand` (including `math/rand/v2`) for tokens, keys, nonces, session IDs, reset codes | Not cryptographically secure | `crypto/rand` (`rand.Read`, `rand.Int`); encode with `base64.RawURLEncoding` |
| `==`, `bytes.Equal` or `strings.EqualFold` on secrets, MACs, tokens | Timing leak | `crypto/subtle.ConstantTimeCompare`, `hmac.Equal` |
| `crypto/md5`, `crypto/sha1`, `crypto/des`, `crypto/rc4` for security | Broken or weak | SHA-256 or better, AES-GCM or ChaCha20-Poly1305 (`crypto/cipher`, `golang.org/x/crypto`); passwords with a slow password hash such as `argon2`/`bcrypt`/`scrypt` from `golang.org/x/crypto` |
| Hard-coded keys or IVs; reused GCM nonces | Key exposure; nonce reuse breaks GCM | Keys from a secret store; random unique nonces |
| JWT libraries: accepting the token's `alg`; no `exp`/`aud`/`iss` checks | Forged or replayed tokens | Pin the expected method in the keyfunc, validate claims |

## 6. Errors and panics

| Flag | Why | Safe alternative |
|---|---|---|
| `_ = f()` or ignored returns on security-relevant calls (auth, signature verify, `rand.Read`, `Close` on written files, `Write`) | Failure treated as success | Check and propagate; fail closed |
| `if err != nil { log; continue }` after a failed authorization or verification | Proceeds as if allowed | Return the error / deny |
| Shadowed `err` (`:=` inside an `if` or block) hiding an earlier error | Lost failure | Review scoping; `go vet` shadow checks (optional analyzer) |
| `defer f.Close()` on a file opened for writing without checking the error | Data loss undetected | Check the `Close` error for writes |
| `panic` on input in request paths without `recover` middleware; recovery that swallows errors silently | Denial of service or hidden failures | Return errors; recover at the boundary and log |
| Logging request bodies, tokens, `Authorization` headers | Secret leakage | Redact; log identifiers only |

## 7. Concurrency

| Flag | Why | Safe alternative |
|---|---|---|
| Shared maps, slices or structs read and written by multiple goroutines without synchronization; package-level mutable state used by handlers | Data races (maps panic on concurrent writes; others corrupt state) | `sync.Mutex`/`RWMutex`, `sync.Map`, channels; confirm with `go test -race` where tests exist |
| Check-then-act on balances, quotas, one-time tokens, files | TOCTOU | Atomic operations, database constraints and transactions |
| Loop variable captured by goroutine closures (older Go semantics; the per-iteration loop variable behaviour changed in Go 1.22, check `go.mod`'s `go` line) | Wrong value used, for example wrong user ID | Pass as argument or copy |
| Goroutines without cancellation or bounds; unbounded `go f()` per request | Leak and exhaustion | `context`, worker pools, `errgroup` with limits |
| `time.After` in loops, unclosed tickers | Memory growth | `time.NewTimer`/`Stop` |
| Per-request data stored in globals or in contexts shared across users | Cross-user leakage | Request-scoped values only |

## 8. Numbers and memory

| Flag | Why | Safe alternative |
|---|---|---|
| `strconv.Atoi`/`ParseInt` result converted to `int32`, `uint`, `uint8`, `uint64`, or used as a size, index or `make` length | Overflow, wraparound, negative lengths, huge allocations | Parse with the target bit size (`ParseInt(s, 10, 32)`), range-check, cap sizes |
| `make([]byte, n)` or `bytes.Buffer.Grow(n)` with attacker-controlled `n` | Memory exhaustion | Upper bound |
| `unsafe`, `reflect` over untrusted structure, `cgo` | Memory safety | Avoid; isolate and review separately |
| `io.ReadAll(r)` on untrusted readers | Unbounded memory | `io.LimitReader` |

## 9. Deserialization

- `encoding/json` into `interface{}` then unchecked type assertions panic or confuse types; use typed structs, `Decoder.DisallowUnknownFields()` where strictness matters, and validate after decoding.
- `encoding/gob`, `encoding/xml` with large untrusted inputs: apply size limits; gob is for trusted peers.
- `yaml` libraries: use strict decoding into typed structs; avoid decoding into maps whose values are later trusted.
- Protobuf/gRPC: check message size limits and auth interceptors on every service, including reflection and health endpoints.

## 10. Optional tools (a human may run these; none is required)

| Tool | Command form | Notes |
|---|---|---|
| `go vet` | `go vet ./...` | Part of the toolchain; finds suspicious constructs |
| `go test -race` | `go test -race ./...` | Detects data races that the tests actually exercise |
| gosec | `gosec ./...` | Static security checks for Go; findings are leads. Install: `go install github.com/securego/gosec/v2/cmd/gosec@latest` |
| govulncheck | `govulncheck ./...` | Reports known vulnerabilities in dependencies that the code actually calls; run inside the module. Install: `go install golang.org/x/vuln/cmd/govulncheck@latest`. Its documentation has described it as an evolving tool; read its current README for output formats. |

State in the report if none were run: "dependency vulnerabilities not checked".
