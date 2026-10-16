# Foreign body grammar and placement provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required syntax and semantic
checking, branch/instantiation provenance, explicit symbol/library dependencies,
roots, effects/traps, and address escapes. Written branch contents cannot alone
establish checking, execution, retention, or removal permission.

## Implemented boundary

`measure_foreign_body` and `parse_foreign_body` consume exact braced header regions
through the existing grammar workspace. A required `Foreign_Body_Scope` distinguishes
file from procedure placement. `Foreign_Body_Result` retains that scope, exact
counts, remaining grammar obligations, body ID, and error state. Invalid enum
values fail with `Invalid_Context` before source/scratch/output access. Ownership,
four scratch allocations, count bounds, cancellation, call-only borrows, no-alias
rules, deterministic allocation-free parsing, and atomic capacities remain intact.
No dependency, host default, external service, or implicit library policy was added.

The owned artifact contains a full file wrapper, selected `Foreign_Body_Region`,
and `Foreign_Declaration_Block`. Ordered `Foreign_Value_Declaration` children share
the local declaration layout without implying local binding scope. Attribute
groups attach explicitly and keep metadata separate from names and signatures.
Empty statements and all source origins remain available; invalid direct items
are retained with findings. Missing braces and trailing tokens recover without
invented tokens or partial publication.

Direct items accept declarations and 'when'. Conditional branches retain ordinary
statement layouts, all conditions/alternatives and braced/'do' bodies, with foreign
declaration roles. They do not inherit the direct-item restriction. File placement
eagerly rejects 'if', 'for', 'switch', 'return', 'defer', and ordinary bare blocks;
procedure placement does not apply those file rules. Private statement frames
carry explicit placement and direct/conditional context, including across attributes
and nested 'when'. Actual branch containers use shared block construction; arbitrary
bare blocks keep ordinary placement checking.
Loop, switch, defer, and label children explicitly preserve inherited contexts;
label attachment cannot bypass eager file-placement checking.

Semantic foreign-value restrictions, symbol and type resolution, attribute policy,
branch selection and handling of non-declaration conditional items remain separate.
Nested procedure bodies stay counted and consume the ordinary body entry with a
fresh procedure context. Whole-body handoffs for imports, nested foreign forms,
directives and opaque operands keep one region, zero body ID, supplied scope, and
prior source errors. Provisional findings are discarded consistently with the
existing grammar handoff contract. No complete compilation-unit success is claimed.

`PAR116` identifies invalid direct items, `PAR117` file placement, `PAR118` outer
braces, and `PAR119` trailing tokens. Inner conditional/list/attribute/value findings
keep their codes. Grammar authorization, literal validity, selected declaration
policy, ABI, library dependencies, and liveness remain independent obligations.

## Evidence and semantic obligations

Seven parser tests cover declaration/metadata/signature roles, nested chains and
'do', file/procedure distinctions, recovery, handoffs, upstream errors, invalid
scope, exact capacities, and scratch reuse. Stress inputs include 2,000 nested
'when' bodies, 2,000 attribute groups, and 1,024 generated streams across both
placements. Calls use a panic allocator and every published result crosses the
immutable syntax storage seam.

Two driver tests compose header -> foreign body -> nested ordinary procedure body
as separate artifacts, retaining exact source/span/full-stream associations.
Foreign placement survives in results while ordinary body parsing resets context.
Independent metadata bytes and literal digits survive source, header/body tree,
and scratch cleanup. Alternating file/procedure calls preserve their own findings
and prior errors without shared mutable policy.

Thirty-six original corpus additions comprise eighteen accepted checks, two
exact-output runtime cases, and sixteen intended rejections. Negative expectations
bind the intended message to severity and LF byte/line/column position on the same
diagnostic. Full streams remain strict comparison inputs. Cases distinguish
selected foreign value/type/initializer/body checks, required attribute syntax,
placement, direct items, 'do' separators, and skipped branch behavior.

The reference rejects invalid attribute syntax inside an inactive foreign 'when'.
It accepts an undeclared signature type, initialized foreign variable, constant,
or procedure definition in inactive branches, then diagnoses those declarations
when selected. File-level 'if'/return/defer/loop/switch syntax is rejected even
under literal-false conditions; procedure placement permits those parsed forms
inside inactive branches. Branch statements in inactive file branches are also
accepted. Eager rejection cannot be generalized from one statement kind.

A foreign 'when' containing a call to an undeclared procedure is accepted even
when its branch is active. This differs from ordinary procedure statement checking:
the compiler must retain foreign conditional provenance and apply the selected
reference's declaration handling rather than guessing that every written call
requires checking or has runtime effects. Runtime fixtures preserve a main
procedure's output across ignored local branch statements and inactive invalid
foreign declarations. Output does not prove emitted symbol removal or ABI behavior.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar context. No upstream code or fixtures were copied. Verification
passes 18 component checks, 300 compiler tests, 25 tooling tests, and 559 reference
cases. Evidence stays in ignored artifacts. Candidate compatibility remains
unmeasured; no compiler CLI, semantic checker, or machine emitter is supplied here.

## Next sequence

Expand directives and file declaration grammar, complex mixed fields, and complete
compilation-unit authorization. Retain explicit placement/library association and
checking/selection provenance before semantic resolution, typed IR with default
first-class reachability/DCE, and an explicit target/ABI for direct encoding.
Observations remain independent of checking, retention, and runtime behavior.
