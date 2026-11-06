# Retained-checker diagnostic audit

The ledger decision and current barrier are described in
[`m3-checker.md`](m3-checker.md). This is an incomplete audit, not permission
to remove the barrier. A locally modeled finding is not necessarily publishable
by the whole-program adapter: it currently stops at any semantic finding and
discards its diagnostic storage.

Reference: `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
Locations refer to the selected upstream source tree.

## Checks examined

| Check | Upstream location | Retained status |
|---|---|---|
| Large nonstatic, nonparameter local/result stack extent, strictly greater than 256 KiB | `checker.cpp:844-867` | Ordinary local declarations record `Stack_Size`; results and loop/switch bindings remain unaudited. The final barrier still applies. Scope vetting and loop/switch reference bindings affect whether the warning is emitted. |
| Unused variables/imports/procedures and shadowing | `checker.cpp:772-923` | Partial fail-closed handling: `retained_block_local_options_known` rejects active vet/style options for several body constructs; full scope usage is not established. |
| Deprecated and custom-warning entity use | `checker.cpp:2269-2277` | Unaudited; attribute handling and use-site coverage both require proof. |
| Disabled `@(init)` procedure warning | `checker.cpp:3218-3257` | Unaudited; do not assume the separately modeled disable-init/fini policy covers this warning. |
| `size_of(&x)` advisory | `check_builtin.cpp:3119-3128` | Modeled locally by `retained_builtin_query`; whole-program warning publication is not modeled. Parentheses are a proven reference distinction. |
| Unsigned `for` conditions always true | `check_stmt.cpp:2793-2826` | Checked root comparisons record `Unsigned_Loop`, including both operand orders and parenthesized conditions; the final barrier still applies. |
| Invalid declaration in switch suggesting `case:` | `check_stmt.cpp:2256-2262` | Unaudited; may occur alongside an independently rejected declaration. |
| Untyped float divided or reduced by typed integer | `check_expr.cpp:4774-4795` | Unmodeled; the final barrier currently prevents false completion. Both constant and invalid exact-value variants have distinct warning text. |
| Redundant cast under vet | `check_expr.cpp:4107-4124`, `4251` | Partial fail-closed handling: represented cast paths stop uncovered when cast vet is enabled; applicability and all paths are unaudited. |
| Implicit context allocator argument under vet | `check_expr.cpp:7175-7195` | Unaudited; omitted defaults and procedure-group trial policy both affect applicability. |
| Conjunctive `where` clause under style vet | `check_expr.cpp:7599-7608` | Unaudited; generic instantiation and file-specific vet policy affect applicability. |
| Global `when` shadowing under vet | `checker_global.cpp:559-605` | Unaudited; selected conditional sources and file scopes determine applicability. |
| Boolean bit-field style warning | `check_type.cpp:1378-1401` | Not reachable: the block is disabled by `#if 0` in the selected reference. |
| Default on a directly written type parameter | `check_type.cpp:3151-3154` | Unmodeled by the retained signature path; `default_typeid_call_reject` and `default_typeid_nil_reject` reach the final barrier despite reference rejection. The old production checker has a separate implementation. |

Independent single-file reference checks with `-thread-count:1` confirmed
warnings and exit status 0 for a `[512][513]u8` local, a `for` condition
comparing a `u8` local with zero, and an untyped `1.0` divided by an `int`
local. With the attested profile `11`, the first two programs reach the final
`File` barrier; the division example stops earlier at a `Binary_Expression`.
These observations do not establish completeness for adjacent forms.

This table does not classify the remaining errors or vet/style paths. A
lexical inventory of `error(` and `warning(` calls found 226 in `checker.cpp`,
129 in `check_decl.cpp`, 145 in `check_stmt.cpp`, 377 in `check_expr.cpp`,
198 in `check_type.cpp`, and 555 in `check_builtin.cpp`. Those counts include
disabled code and comments, omit other diagnostic helpers and vet checks, and
do not establish reachability or modeling. Each remaining category needs
source-level classification, including inactive code and the selected options,
before completion can be authorized. Assembly diagnostics and parser/driver
diagnostics have separate entry paths and also need explicit disposition.
