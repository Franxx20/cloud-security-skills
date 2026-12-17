# Review checklist by class

For each class: what to look for, the question to ask, and the usual default severity. Adjust severity with evidence (reachability, precondition, data sensitivity). Language idioms are in `python.md` and `go.md`.

## Contents

1. Injection
2. Authentication and authorization
3. Secrets and credentials
4. Unsafe deserialization and parsing
5. Cryptography misuse
6. Input validation and resource exhaustion
7. Error handling and information leakage
8. Concurrency
9. Dependency posture
10. Insecure defaults

## 1. Injection

- **SQL**: any query built by string concatenation, formatting or interpolation that includes request, file, queue or environment data. Safe form: bound parameters; identifiers and sort directions from an allow-list. Default `blocker` when input is attacker-controlled and reachable.
- **Command**: process execution through a shell, or with a user-controlled program name, argument beginning with `-`, or path. Safe form: fixed program, argument vector, no shell, `--` separator where supported, allow-listed values.
- **Template**: user input used as template source (server-side template injection), or autoescaping disabled/bypassed in HTML templates; text templates used for HTML.
- **Path traversal**: user input used to build a file path (`..`, absolute paths, symlinks, archive entry names). Safe form: resolve against a base directory and verify containment, or use a rooted file API; reject absolute paths.
- **SSRF**: server-side requests to a user-supplied URL or host. Check scheme allow-list, resolved IP not private/loopback/link-local (including the cloud metadata address), redirects, DNS rebinding (validate the connected address), and whether response bodies are returned to the caller.
- **Other sinks**: LDAP, XPath, NoSQL operators, header injection (CRLF), log injection (newlines in logged values), regex built from input, email headers, open redirects (unvalidated redirect target).

## 2. Authentication and authorization

- Every handler or RPC that touches a resource must: authenticate the caller, authorize the specific action on the specific object (ownership or role check, not just "logged in"), and fail closed.
- Look for: routes registered outside the auth middleware group; decorators missing on one of several similar handlers; object IDs taken from the path or body without an ownership check (IDOR); admin-only operations reachable by normal users; trust of client-supplied identity or role fields; mass assignment (binding the whole request body onto a model, including `is_admin`).
- Tokens and sessions: signature and algorithm verification, expiry, audience, issuer; token comparison in constant time; session fixation; cookie flags (`Secure`, `HttpOnly`, `SameSite`); CSRF protection on state-changing browser-facing endpoints.
- Service-to-service: mutual authentication or signed requests; no reliance on network location alone.
- Default `blocker` for a reachable missing check on a sensitive operation; `should-fix` for defence-in-depth gaps.

## 3. Secrets and credentials

- Literals in source, config, fixtures, notebooks, Dockerfiles, CI files, examples that look real. Report file:line and kind only.
- Secrets written to logs, error messages, URLs (query strings), analytics, exceptions, debug endpoints.
- Credentials with excessive scope, long-lived keys where short-lived credentials exist, shared credentials between environments.
- Secrets loaded from environment or a secret store: confirm they are not echoed back to clients or logged at startup.
- A committed real-looking secret is `blocker` (rotate; history cleanup is a separate step).

## 4. Unsafe deserialization and parsing

- Deserializing untrusted data with formats that can construct arbitrary objects or run code (Python pickle/marshal/shelve, `yaml.load` with unsafe loaders; Go `encoding/gob` with untrusted input in sensitive contexts).
- XML: external entities, DTDs, entity expansion. Archives: path traversal in entry names, symlinks, decompression bombs. Images and documents: size and dimension limits.
- JSON/YAML/protobuf into permissive types then used as trusted structure; unchecked type assertions; missing schema validation; `DisallowUnknownFields` equivalents when strictness matters.
- Default `blocker` when untrusted data reaches an object-constructing deserializer.

## 5. Cryptography misuse

- Home-made crypto, ECB mode, static or reused IV/nonce, hard-coded keys, short keys, non-authenticated encryption where integrity matters.
- Weak hashes (MD5, SHA-1) for security purposes; fast hashes for passwords (use a memory-hard or iterated password hash designed for that purpose).
- Non-cryptographic randomness for tokens, session IDs, reset codes, keys, nonces.
- TLS: certificate verification disabled, hostname checks off, old protocol versions allowed, custom trust stores without need.
- Non-constant-time comparison of secrets, MACs and tokens.
- Signature verification that accepts the algorithm named in the untrusted token itself.

## 6. Input validation and resource exhaustion

- Missing limits on request body size, upload size, JSON depth, array lengths, pagination page size, regex input length (catastrophic backtracking), recursion depth, decompressed size, number of concurrent connections or goroutines/threads.
- Integer issues: overflow or sign problems when converting parsed input to a smaller type, then using it as a length, index or allocation size.
- Timeouts: outbound HTTP, database, RPC and server-side read/write timeouts absent.
- Validation by deny-list instead of allow-list; validation of the decoded form versus the form used (double decoding, Unicode normalization).
- Unbounded caches, queues or maps keyed by user input.

## 7. Error handling and information leakage

- Stack traces, SQL errors, file paths, internal hostnames, versions or configuration returned to clients; debug modes enabled.
- Errors swallowed or ignored on security-relevant calls (auth checks, signature verification, permission checks, crypto operations) so the code proceeds as if the check passed.
- User enumeration through different messages or timing for "no such user" versus "wrong password".
- Fail-open defaults on error (an exception during an authorization check returns allow).
- Sensitive data in logs or metrics labels.

## 8. Concurrency

- Shared mutable state without synchronization (global maps, caches, singletons, request-scoped data stored globally).
- Time-of-check to time-of-use gaps: check then act on files, balances, quotas, one-time tokens, idempotency keys; fix with atomic operations or database constraints.
- Race on authorization state (permission revoked while a long operation continues).
- Resource leaks that become denial of service: unclosed connections, goroutines or threads blocked forever.
- Go: data races (run tests with the race detector if tests exist); Python: threads sharing non-thread-safe objects, async code mixing blocking calls.

## 9. Dependency posture

- New or changed dependencies in the diff: need, maintenance status, typosquat-like names, install-time scripts, pinned versions and hashes, lock file updated consistently.
- Known vulnerabilities (run the optional tools in the language files if a human allows; otherwise list the versions to check).
- Vendored or copied code; dependencies fetched from unpinned URLs or branches; `latest` tags in Dockerfiles and CI.
- Report what was and was not checked; do not claim "no known vulnerabilities" without a tool run you can quote.

## 10. Insecure defaults

- Debug on, permissive CORS (`*` with credentials), listen on all interfaces by default, authentication optional by default, TLS verification off by default, wide file permissions (world-readable keys), default credentials, verbose errors on, telemetry sending sensitive data.
- Defaults that are safe only if every caller passes the right argument (a function with `verify=False` or `allow_unsafe=True` parameters defaulting open).
- Configuration flags that disable security controls without a loud warning.
