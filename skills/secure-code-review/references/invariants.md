# Invariant enumeration

Purpose: a single bug is usually one instance of a rule the code base fails to enforce uniformly. Naming the rule and searching for every other place it could break turns one finding into complete coverage.

## Procedure

1. **State the invariant** in one sentence, as a rule that should hold for every path: "Every <operation> that <condition> must <requirement>."
2. **List the sibling paths.** A sibling is any other place that could break the same rule:
   - other call sites of the same function, helper or decorator;
   - other handlers, routes, RPC methods, queue consumers, CLI commands doing the same kind of operation;
   - other parsers or constructors of the same input type;
   - other branches of the same function (error paths, fallbacks, legacy paths, feature flags);
   - the same pattern in neighbouring modules, tests-as-examples and generated clients;
   - alternative entry points to the same resource (v1 and v2 APIs, admin and public routes, bulk and single operations).
3. **Search deliberately.** Use the specific names involved (function, decorator, query pattern, table name, header name) and record each search term. For "every handler" invariants, enumerate the route registrations first, then check each handler.
4. **Classify each sibling:**
   - `OK` - checked, the rule holds; cite file:line and the line that enforces it.
   - `Violation` - becomes its own finding with its own severity, location and fix.
   - `Unable to determine` - say why (code not provided, dynamic dispatch, generated code).
5. **Escape hatch:** "no generalizable invariant" is allowed for pure style items. Give the reason in a few words. It is not allowed for anything touching input handling, authorization, secrets, crypto, or process/file/network access.

## Worked example (illustrative)

Finding: `GET /reports/{id}` in `reports/views.py:48` returns the report without checking that it belongs to the caller.

- Invariant: "Every handler that loads a record by identifier from the request must verify the authenticated caller may access that record."
- Siblings searched (terms: `Report.objects.get`, `get_object_or_404(Report`, `/reports/`, `report_id`):
  - `reports/views.py:71` `DELETE /reports/{id}`: OK, `if report.owner_id != request.user.id: raise PermissionDenied` at line 74.
  - `reports/views.py:95` `GET /reports/{id}/export`: Violation, no ownership check -> separate finding.
  - `reports/tasks.py:22` `generate_report(report_id)` queue consumer: Unable to determine, caller identity is not carried in the message; flag as should-fix (add `owner_id` to the message and check it).
  - `api/v2/reports.py:30` list endpoint: OK, queryset filtered by `owner=request.user`.
- Report: one `blocker` (original), one `blocker` (export), one `should-fix` (consumer), two `OK` entries.

## Common invariants worth checking

- Every query that includes request data uses bound parameters.
- Every outbound request to a caller-influenced URL goes through the shared URL validator.
- Every file path built from input is confined to its base directory.
- Every handler is registered behind the authentication layer, and every resource access is authorized for the specific object.
- Every secret comparison is constant time; every random value used as a secret comes from the cryptographic generator.
- Every external call has a timeout; every request body has a size limit.
- Every deserializer used on untrusted input is data-only.
- Every error from a security check fails closed.
