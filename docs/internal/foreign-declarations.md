# Foreign declaration headers, paths, and checking provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required checking and selection
provenance, explicit library/symbol dependencies, roots, address escapes, effects,
and traps. Foreign spelling cannot alone require retention or suppress diagnostics.

## Implemented boundary

The whole-file parser retains foreign imports, their paths, and foreign blocks
in the file syntax tree. Literal decoding, constant-string requirements, path
validity, library resolution, file/procedure placement, ABI/convention, external
symbol names, linking, and roots remain independent obligations.

## Evidence and semantic obligations

Driver tests retain foreign declarations and independently decoded path bytes,
including embedded NUL, after source release. No literal success grants path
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
semantic consumers.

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
