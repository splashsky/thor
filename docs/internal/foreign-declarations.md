# Foreign declaration headers, paths, and checking provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required checking and selection
provenance, explicit library/symbol dependencies, roots, address escapes, effects,
and traps. Foreign spelling cannot alone require retention or suppress diagnostics.

## Implemented boundary

`measure_foreign` and `parse_foreign` consume a selected declaration through the
existing opaque grammar workspace. `Foreign_Result` carries exact counts, remaining
grammar obligations, an artifact-local declaration ID, and source-error state.
Owned publication wraps the full file and exact `Declaration_Region`, preserving
source/raw origins without patching outlines. All four scratch allocations, token
bounds, call-only borrows, exclusive reuse, cancellation, deterministic allocation-
free parsing, and failure-atomic capacities retain their existing contracts. No
dependencies, target defaults, I/O, callbacks, or hidden mutable policy were added.
The shared private entry context is one enum value, replacing independent entry
booleans. All expression/type/body/foreign wrappers select their own context on
every call; impossible context combinations cannot leak through scratch reuse.

Imports retain 'foreign'/'import', an optional written library name, and ordered
`Foreign_Path_List`. Single paths require a quoted/raw/multiline literal; braced
lists parse ordinary value expressions without ranges. Trailing commas and final
synthetic separators are retained; explicit semicolons and newline attachment
between a library name and import path are rejected. Empty braced lists and
explicit blank import names receive findings. Missing recovery children are
omitted, avoiding empty spans outside their declaration. Omitted names never
create synthetic binding tokens or guessed path-derived identities.

Blocks retain 'foreign', optional library name, and braced `Foreign_Body_Region`.
Iterative scanning establishes only brace extent; even empty bodies count as one
remaining foreign-declaration grammar obligation. Ordinary statement-body parsing
cannot discharge that context. Path expressions retain nested procedure-body
obligations. Opaque path productions preserve the whole selected range with a zero
declaration ID, one counted region, and prior source errors; provisional findings
are discarded consistently with the existing grammar handoff contract.

Findings `PAR109` through `PAR115` distinguish entry/header, blank import names,
paths, separators/closers, block braces, and trailing tokens. Inner operand findings
retain their codes. Literal decoding, constant-string requirements, path validity,
library resolution, file/procedure placement, foreign body contents, ABI/convention,
external symbol names, linking, and roots remain independent obligations. No
complete compilation-unit or foreign-body success is claimed.

## Evidence and semantic obligations

Seven parser tests cover ordered roles, single/braced paths, anonymous/named/blank
block headers, synthetic/explicit separators, recovery, body and nested-procedure
regions, opaque handoffs, prior errors, exact capacities, invalid APIs, and reuse
across expression/type/body/foreign entries. Stress cases include 2,000 nested
value groups, 2,000 paths, and 1,024 generated foreign streams. Measurement and
publication use a panic allocator; all published nodes cross immutable storage
validation.

Two driver tests consume attributed foreign outline regions into separate immutable
trees. Raw path origins decode into independent caller-owned byte buffers,
including embedded NUL, surviving outline/source/scratch release. Foreign bodies
remain counted. Another path has clean grammar but an invalid Unicode escape,
preserving its independent literal diagnostic. No literal success grants path
validity or library-resolution permission.

Forty-one original corpus additions include three exact-output runtime cases,
seventeen accepted checks, and twenty-one intended rejections. Negative expectations
bind the intended diagnostic to its severity and LF byte/line/column position;
full streams remain strict comparison inputs. They cover path/list/constant rules,
conditional values, headers, local placement, attribute propagation, foreign body
restrictions, required unused checking, and inactive 'when' selection.

The selected reference can omit an unused foreign procedure and its nonexistent
library from a successful executable. Anonymous and local foreign declarations
can also remain unlinked when unused. In contrast, an unused signature referring
to an undeclared type and an unused import path referring to an undeclared name
are rejected. Those same checks can be suppressed inside an inactive 'when'.
Default liveness therefore requires explicit checking/selection provenance and
symbol-to-library edges, not unconditional library roots or blanket dead-source
check suppression. Runtime output alone does not establish emitted symbol removal,
ABI correctness, or behavior of actual external calls.

Braced paths can use constant identifiers, concatenation, and compile-time 'when'
values; runtime 'if' values fail the constant-string requirement. A single bare
identifier remains a syntax error. Foreign block bodies allow procedures/variables
and selected 'when' declarations, with separate restrictions on types, constants,
initializers, and procedure definitions. These belong to foreign declaration and
semantic consumers; token-only bodies do not enforce them.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar context. No upstream code or fixtures were copied. Verification
passes 18 component checks, 291 compiler tests, 25 tooling tests, and 523 reference
cases. Evidence stays under ignored artifacts. Candidate compatibility remains
unmeasured; no compiler CLI, semantic checker, or machine emitter is supplied here.

## Next sequence

Foreign-body declaration grammar and its nested attribute/'when' rules now have
an explicit entry; see `foreign-bodies.md`. Expand directives, complex mixed
fields, and complete compilation-unit authorization.
Retain separate literal/path/file policy and explicit semantic resolution, ABI,
checking, initialization, and symbol/library provenance. Establish typed IR with
default first-class reachability/DCE alongside an explicit target before encoding.
Observation remains independent of checking, retention, and runtime behavior.
