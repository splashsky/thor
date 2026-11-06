# Retained-checker diagnostic audit

The ledger decision and development completion entry are described in
[`m3-checker.md`](m3-checker.md). This is an incomplete audit, not permission
for the production switch. A locally modeled finding is not necessarily
publishable: graph stages with unproven recovery remain uncovered.

Reference: `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
Locations refer to the selected upstream source tree.

## Inventory

Run `python tools\diagnostic_inventory.py --source-root <reference-src>
--output build\diagnostic-inventory.json`. It records the actual reference
version and binary digest, a digest for each `check*.cpp` source, and ordered
diagnostic-call and vet/style candidates with one-based lines and UTF-8 byte
columns. It ignores C++ comments and literals but deliberately does not
evaluate preprocessor conditions or claim that a candidate is reachable.
Call-like declarations and disabled code can therefore appear; other
diagnostic helpers and parser/driver checks need separate review. The inventory
is evidence for the manual classification below, not a classification or a
proof that the selected source matches the binary.

## Checks examined

| Check | Upstream location | Retained status |
|---|---|---|
| Large nonstatic, nonparameter local/result stack extent, strictly greater than 256 KiB | `checker.cpp:844-867` | Ordinary local declarations and named results record `Stack_Size`; loop/switch bindings remain unaudited. Scope vetting and loop/switch reference bindings affect whether the warning is emitted. |
| Unused variables/imports/procedures and shadowing | `checker.cpp:772-923` | Partial fail-closed handling: `retained_block_local_options_known` rejects active vet/style options for several body constructs; full scope usage is not established. |
| Deprecated and custom-warning entity use | `checker.cpp:2269-2277` | Unaudited; attribute handling and use-site coverage both require proof. |
| Disabled `@(init)` procedure warning | `checker.cpp:3218-3257` | Unaudited; do not assume the separately modeled disable-init/fini policy covers this warning. |
| `size_of(&x)` advisory | `check_builtin.cpp:3119-3128` | Modeled locally by `retained_builtin_query`; completed bodies publish the warning. Parentheses are a proven reference distinction. |
| Unsigned `for` conditions always true | `check_stmt.cpp:2793-2826` | Checked root comparisons record `Unsigned_Loop`, including both operand orders and parenthesized conditions. |
| Invalid declaration in switch suggesting `case:` | `check_stmt.cpp:2256-2262` | Unaudited; may occur alongside an independently rejected declaration. |
| Untyped float divided or reduced by typed integer | `check_expr.cpp:4774-4795` | Unmodeled; the observed reproducer stops earlier at binary checking. Both constant and invalid exact-value variants have distinct warning text. |
| Redundant cast under vet | `check_expr.cpp:4107-4124`, `4251` | Partial fail-closed handling: represented cast paths stop uncovered when cast vet is enabled; applicability and all paths are unaudited. |
| Implicit context allocator argument under vet | `check_expr.cpp:7175-7195` | Unaudited; omitted defaults and procedure-group trial policy both affect applicability. |
| Conjunctive `where` clause under style vet | `check_expr.cpp:7599-7608` | Unaudited; generic instantiation and file-specific vet policy affect applicability. |
| Global `when` shadowing under vet | `checker_global.cpp:559-605` | Unaudited; selected conditional sources and file scopes determine applicability. |
| Boolean bit-field style warning | `check_type.cpp:1378-1401` | Not reachable: the block is disabled by `#if 0` in the selected reference. |
| Default on a directly written type parameter | `check_type.cpp:3151-3154` | Resolved `typeid` parameter defaults record `Typeid_Default` in ordinary and deferred generic signatures. The old production checker has a separate implementation. |
| Distinct vector or SOA pointer | `check_decl.cpp:481-492` | Explicit distinct SIMD and SOA-pointer declarations record `Distinct_SIMD` and `Distinct_SOA_Pointer`, including top-level parentheses and `#type` wrappers. |
| Distinct type inside a helper or another distinct | `check_type.cpp:4851-4858` | The resolved declaration records `Nested_Distinct_Use` at each nested distinct type. |
| Procedure body with `none` convention | `check_decl.cpp:2386-2391` | A checked body records `Procedure_None`; runtime-package exclusion remains conservative. |
| Direct constant shadow of named result | `checker.cpp:2164-2170` | A constant in the direct body scope records `Named_Result_Shadow` when its name matches a result. |
| Import cycle | `checker.cpp:6393-6399` | `Import_Cycle` records an actual cycle edge after the complete supplied import graph is bound. |
| Nonassignment loop post | `check_stmt.cpp:2829-2834` | A checked nonassignment post records `Loop_Post`. |
| Map/bit-set iteration name ambiguous with membership | `check_stmt.cpp:1895-1905`, `1952-1962` | A matching single outer binding records `Loop_Membership_Shadow`. |
| Distinct Boolean logical result | `check_expr.cpp:4831-4834` | A checked logical operation with a distinct Boolean operand records `Logical_Distinct`. |
| Discarded invalid-arity trap/unreachable call | `check_stmt.cpp:2458-2467` | Records `Diverging_Arity_Result` when its result is not consumed. |
| Nonconstant polymorphic value recovery | `check_type.cpp:3374-3380` | Records `Generic_Value_Recovery` when the nonconstant-value diagnostic is produced. |
| False generic `where` condition | `check_expr.cpp`, `check_type.cpp` generic instantiation | Records `Generic_Where_False`: reference runs with default threading repeated the condition/definitions nondeterministically, while single-thread runs did not. The retained graph does not receive a worker-count proof. |
| Local variable attributes outside represented policies | `checker.cpp:5258-5259` | Records `Local_Attribute` for a local attribute outside the represented storage/tag policies. |
| Deferred local forward references | `check_stmt.cpp:2899-2902` | A checked local name declared after its use within a defer records `Deferred_Forward_Name`. |
| Unparenthesized postfix exit composition | `parser.cpp:3934-3941` | A checked exit directly used by a postfix expression records `Postfix_Exit_Parentheses`. |
| Discarded type-valued optional exit | `check_stmt.cpp:2496-2499` | Records `Optional_Type_Statement` when the optional exit's type operand is not consumed. |
| Invalid expression statement | `check_stmt.cpp:2421-2499` | Records `Invalid_Expression_Statement` when an invalid operand reaches statement checking; the reference can also report an unused expression. |

Independent single-file reference checks with `-thread-count:1` confirmed
warnings and exit status 0 for a `[512][513]u8` local, a `for` condition
comparing a `u8` local with zero, and an untyped `1.0` divided by an `int`
local. With the attested profile `11`, the first two programs now record their
respective obligations; the division example stops earlier at a `Binary_Expression`.
These observations do not establish completeness for adjacent forms.

This table does not classify the remaining errors or vet/style paths. A
lexical inventory of `error(` and `warning(` calls found 226 in `checker.cpp`,
129 in `check_decl.cpp`, 145 in `check_stmt.cpp`, 377 in `check_expr.cpp`,
198 in `check_type.cpp`, and 555 in `check_builtin.cpp`. Those counts include
disabled code and comments, omit other diagnostic helpers and vet checks, and
do not establish reachability or modeling. Each remaining category needs
source-level classification, including inactive code and the selected options,
before the production switch can be authorized. Assembly diagnostics and
parser/driver diagnostics have separate entry paths and also need explicit
disposition.
