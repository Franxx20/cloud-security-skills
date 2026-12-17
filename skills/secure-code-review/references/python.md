# Python pitfalls and safe alternatives

Each row: the pattern to flag, why it fails, the safe alternative. Flag a pattern only when untrusted data can reach it, or when it is unsafe regardless of input (marked "always").

## Contents

1. Process execution and code execution
2. Deserialization and parsing
3. SQL and templates
4. Files, temp files and archives
5. Network and TLS
6. Cryptography and randomness
7. Language behaviours that bite
8. Web frameworks
9. AWS SDK usage
10. Optional tools

## 1. Process execution and code execution

| Flag | Why | Safe alternative |
|---|---|---|
| `subprocess.run(cmd, shell=True)` or `Popen(..., shell=True)` with any interpolated data; `os.system`, `os.popen` | The string is parsed by a shell, so metacharacters in data run commands | `subprocess.run([prog, arg1, arg2], shell=False, check=True, timeout=N)`; validate against an allow-list; put `--` before positional user data; use `shlex.quote` only when a shell is unavoidable |
| User-controlled program name or an argument that starts with `-` | Option injection (for example into `git`, `tar`, `curl`) | Fixed program path, allow-list for values, `--` separator |
| `eval`, `exec`, `compile` on data; `__import__`/`getattr` driven by input | Arbitrary code execution | `ast.literal_eval` for literals; dispatch table of allowed names |
| `input()` in legacy Python 2 code paths | Evaluates input | Python 3 only; flag if the code can run on 2 |

## 2. Deserialization and parsing

| Flag | Why | Safe alternative |
|---|---|---|
| `pickle.load(s)`, `marshal`, `shelve`, `dill`, `jsonpickle` on data from outside the trust boundary | The `pickle` documentation warns it is not secure and can execute arbitrary code during unpickling | JSON or another data-only format; if pickle is unavoidable, only between trusted processes with authenticated, integrity-protected channels |
| `yaml.load(x)` with the full or unsafe loaders (including `Loader=yaml.Loader`, `UnsafeLoader`) | Can construct arbitrary Python objects | `yaml.safe_load` |
| `xml.etree`, `xml.dom`, `xml.sax`, `lxml` parsing untrusted XML | Entity expansion and external entity risks vary by parser and version; the standard library XML documentation lists vulnerabilities per module | `defusedxml` parsers, or disable DTDs and entity resolution explicitly |
| `zipfile.extractall`, `tarfile.extractall` on untrusted archives | Entry names with `..` or absolute paths, symlinks, decompression bombs | Check each member's resolved path stays under the destination; use the extraction filters `tarfile` provides where the interpreter version supports them (read the `tarfile` documentation for your version); cap total size |
| `json.loads` into dicts then trusting keys/types | Missing validation, type confusion | Validate with a schema or typed model (for example pydantic) and reject unknown fields where strictness matters |
| Regular expressions built from input or with nested quantifiers on untrusted text | Catastrophic backtracking | Escape with `re.escape`, limit input length, avoid nested quantifiers |

## 3. SQL and templates

| Flag | Why | Safe alternative |
|---|---|---|
| `cursor.execute(f"... {x}")`, `"..." % x`, `"..." + x`, `.format()` into SQL | SQL injection | `cursor.execute("... WHERE id = %s", (x,))` using the driver's placeholder style (`%s`, `?`, `:name` vary by driver); ORMs with bound parameters |
| ORM raw escape hatches: Django `.raw()`, `.extra()`, `RawSQL`; SQLAlchemy `text()` with interpolation | Same | Bind parameters (`text("... :id")` with `{"id": x}`) |
| Dynamic identifiers or `ORDER BY` from input | Parameters do not bind identifiers | Allow-list mapping from input to column names |
| `jinja2.Environment(autoescape=False)` for HTML; `render_template_string(user_input)`; `Template(user_input)`; `Markup`/`mark_safe` on input | XSS and server-side template injection | `select_autoescape`, fixed templates, escape instead of `Markup`; never use input as template source |

## 4. Files, temp files and archives

| Flag | Why | Safe alternative |
|---|---|---|
| `open(os.path.join(base, user))` | `os.path.join` discards the base when the second argument is absolute, and `..` escapes | Resolve with `os.path.realpath` (or `Path.resolve`) and verify it is inside the resolved base (`Path.is_relative_to`); reject absolute input |
| `tempfile.mktemp()` | Documented as deprecated and racy: the name is not reserved | `tempfile.mkstemp()`, `NamedTemporaryFile`, `TemporaryDirectory` |
| Predictable names in `/tmp`, world-writable directories | Symlink and race attacks | Create with `tempfile`; set restrictive modes (`os.open(..., 0o600)`) |
| `os.chmod(path, 0o777)`, writing keys with default umask | Over-broad permissions | Explicit minimal mode |
| Serving user-chosen filenames via `send_file` or static handlers | Traversal | Framework helpers that confine to a directory (for example `send_from_directory`) |

## 5. Network and TLS

| Flag | Why | Safe alternative |
|---|---|---|
| `requests.get(..., verify=False)`, `ssl._create_unverified_context`, `urllib3.disable_warnings`, `CERT_NONE` | Disables certificate verification | Default verification; custom CA via `verify="/path/ca.pem"` |
| `requests` calls without `timeout=` | Requests does not time out by default, so a stalled peer hangs the worker | `timeout=(connect, read)` |
| Fetching a user-supplied URL | SSRF | Scheme allow-list, resolve and check the address is public, disable or re-validate redirects, restrict response size |
| `http://` endpoints for credentials or tokens | Cleartext | HTTPS only |
| Binding a server to `0.0.0.0` by default | Unintended exposure | Loopback default, explicit opt-in |

## 6. Cryptography and randomness

| Flag | Why | Safe alternative |
|---|---|---|
| `random` module for tokens, reset codes, session IDs, keys | Not cryptographically secure | `secrets.token_urlsafe`, `secrets.token_bytes`, `secrets.choice` |
| `hashlib.md5`/`sha1` for passwords or integrity of untrusted data | Weak or fast | For passwords use a deliberately slow password hash (`hashlib.scrypt`, or a maintained argon2/bcrypt library); for integrity SHA-256 or better; HMAC for authentication |
| `==` comparing tokens, MACs, signatures | Timing leak | `hmac.compare_digest` |
| `AES.MODE_ECB`, reused IV/nonce, hard-coded keys | Pattern leakage, key reuse | AEAD (for example AES-GCM or ChaCha20-Poly1305 from the `cryptography` package) with unique nonces; keys from a secret store |
| JWT decode with `verify_signature=False` or `algorithms` unset | Accepts forged tokens | Fixed `algorithms=[...]`, verify audience, issuer, expiry |

## 7. Language behaviours that bite

- `assert` is removed when Python runs with `-O`; never use it for authentication, authorization, validation or invariants an attacker can trip. Use explicit `if ...: raise`.
- Mutable default arguments and module-level state shared across requests can leak data between users.
- `except Exception: pass` around a security check makes it fail open.
- Broad `str.format` or `%` on attacker-controlled format strings can read attributes of passed objects (`"{0.__class__}"`).
- `logging` of full request bodies, headers, or exceptions that include credentials.
- Float comparison and integer parsing: `int()` accepts underscores and Unicode digits; normalise before validating.
- Threads and async: sharing non-thread-safe clients and caches; blocking calls inside event loops causing stalls (denial of service).

## 8. Web frameworks

- Flask: `app.run(debug=True)` in non-dev code (Werkzeug debugger allows code execution), `SECRET_KEY` hard-coded, `send_file` with input paths, missing CSRF protection on form posts.
- Django: `DEBUG = True`, `ALLOWED_HOSTS = ["*"]`, `@csrf_exempt` on state-changing views, `mark_safe` on input, `SECRET_KEY` committed, `.raw()`/`.extra()`, missing `permission_classes` or `login_required` on one of several views.
- FastAPI/Starlette: endpoints missing the auth dependency, `CORSMiddleware` with `allow_origins=["*"]` plus credentials, request bodies without size limits, response models that include secrets.
- Lambda/serverless handlers: event fields trusted without validation (API Gateway authorizer context is trusted; query/body is not), secrets in environment variables logged at startup.

## 9. AWS SDK usage (boto3)

- Hard-coded access keys or session tokens; credentials passed in client constructors from config files.
- `verify=False` on clients; broad `Resource: "*"` policies generated in code; `s3.put_object(ACL="public-read")`; building bucket names or keys from user input without validation; presigned URLs with long expiry and write permission.
- Catching `ClientError` and ignoring `AccessDenied` on security-relevant calls.

## 10. Optional tools (a human may run these; none is required)

| Tool | Command form | Notes |
|---|---|---|
| Bandit | `bandit -r PATH` | Static checks for common Python security issues. Findings are leads, not verdicts. Only the recursive `-r` form was verified; read `bandit --help` for others. |
| pip-audit | `pip-audit -r requirements.txt` | Checks pinned requirements against vulnerability databases. Needs network access; supports other output formats (see its help). |
| pip hash checking | `pip install --require-hashes -r requirements.txt` | Pins by hash; a supply-chain control to recommend, not to run in review. |

State in the report if none were run: "dependency vulnerabilities not checked".
