# Python: running tests and writing the regression test

Commands were run with pytest 8.4.1; check `python -m pytest --version` and `python -m pytest --help` for the version in use. Use the interpreter and environment the project's CI uses (virtual environment, `uv run`, `tox`, `nox`); read the workflow file for the exact command.

## Running tests

| Goal | Command |
|---|---|
| One test by node id | `python -m pytest "tests/test_orders.py::TestOrder::test_empty_cart"` |
| One parametrised case | `python -m pytest "tests/test_orders.py::test_total[negative]"` |
| By keyword expression | `python -m pytest tests -k "empty and not slow"` |
| Stop at first failure | `python -m pytest tests -x` (or `--maxfail=N`) |
| Re-run last failures | `python -m pytest --lf` |
| List what would run | `python -m pytest tests --collect-only -q` |
| Whole suite | the exact command CI runs, for example `python -m pytest` |
| Shorter tracebacks | `--tb=short` (styles: auto, long, short, line, native, no) |

- `-k` matches substrings of test names, class names, module names and parameter ids; combine with `and`, `or`, `not`. Confirm with `--collect-only -q` that it selects what you meant.
- Selection that matches nothing runs zero tests: with `-k` pytest exits with code 5 ("no tests collected"). Always check the count of tests that ran.
- `--lf` reruns only earlier failures and hides new breakage elsewhere; finish with the full suite.
- If the project uses markers, strict marker checking is `--strict-markers`.

## Parametrised test shape

```python
import pytest

@pytest.mark.parametrize(
    ("items", "want"),
    [
        ([], 0),            # the reported defect: empty input
        ([5], 5),
        ([5, -5], 0),
    ],
    ids=["empty", "single", "cancels"],
)
def test_total(items, want):
    assert total(items) == want
```

- Name each case with `ids=` so a failure names the case and `-k` can select it.
- Put the case that reproduces the report first and keep it minimal.
- Assert the specific outcome (value, exception type and message) rather than "does not raise". For expected errors use `with pytest.raises(ValueError, match="..."):`.
- Use `tmp_path` for files, `monkeypatch` for environment and attributes. Do not touch real paths, networks or credentials in a unit test.

## Red for the wrong reason

Confirm the failure message points at the defect. Common false reds:

- `ImportError` or `ModuleNotFoundError`: wrong package path, missing `__init__.py`, test run from the wrong directory, or the environment lacks the project (install step missing).
- `fixture 'x' not found`: fixture defined in another `conftest.py` scope, or a typo.
- `NameError` or `AttributeError` in the test itself: a typo in the new test.
- Collection error that hides the test: syntax error in a sibling file; the run reports "error" not "failed".
- Test passes for the wrong reason because a mock returns the buggy value, or the assertion compares the object to itself.
- Failure caused by test order or shared state (module-level cache, global settings, leftover files): the test fails alone and passes in the suite, or the reverse. Run it alone and in the suite.
- Time, locale, timezone or random-seed dependence: pin the input in the test, do not add waits.
- Assertion raised inside the code under test for an unrelated reason (a different precondition than the defect). Read the traceback frames, not only the last line.

## Race and flake investigation

Run the single test in a loop (shell loop of 20 to 50 runs) and with the suite order changed only if the project already supports it. Prefer removing the shared state or awaiting the actual event. Do not add `time.sleep`.

## Checks after the fix

Run what the project configures: linter, formatter check, type checker (for example `ruff check`, `mypy`, `pyright` if the project uses them; read the config and CI file, do not introduce a tool the project does not use).
