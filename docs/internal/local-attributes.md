# Local declaration attributes and policy provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve attribute placement, required
checking and instantiation provenance, effects/traps, and address escapes. Written
metadata cannot itself establish roots, retention, exports, purity, or removal.

## Implemented boundary

Statement bodies now retain attribute chains attached to local declarations.
`Attributed_Declaration` separates an ordered `Attribute_List` from its declaration.
Each `Attribute_Group` retains '@' and either one shorthand name or a parenthesized
`Attribute_Argument_List`. Entries retain names, optional '=', and value expressions.
Empty groups and trailing commas remain explicit syntax. Arbitrary attribute names
are retained without a built-in policy allowlist or normalized semantic flags.

Groups can be separated from one another and the declaration by synthetic newlines.
Entry commas and a final synthetic separator before ')' follow local list rules.
Explicit semicolons cannot replace commas or bridge attachment through an empty
statement. Values keep their own expression contexts, and procedure values and
initializers retain separately counted body-grammar regions.

`PAR105` through `PAR108` report introducer/name, group separator/closing, and
declaration attachment constraints. Inner operand findings keep their existing
codes. Recovery retains invalid names, omitted values/declarations/closers, or an
invalid attached statement with findings. No declaration or source token is invented.
Opaque values and foreign/import/header forms still hand off the whole selection,
discarding provisional findings and preserving prior errors.

Attribute chains share one explicit iterative frame. Bare shorthand groups avoid
redundant entry/list wrappers so long chains retain `2 * capacity + 8` scratch bounds.
The workspace still has four explicit allocations, immutable call-only borrows,
allocation-free measurement/publication, atomic capacities, deterministic recovery,
and owned output independent of scratch reuse. No public API, component dependency,
global context, semantic cache, target/ABI default, or external service was added.

The driver test consumes a procedure body into a separate immutable tree and
distinguishes attribute metadata from the attached local declaration. Attribute
strings/numbers and initializer numbers decode through authentic raw origins into
independent caller buffers. Source/span/full-stream association and artifact-local
IDs remain explicit; text/digits survive artifact, workspace, and source cleanup.

## Evidence and semantic obligations

Eight parser tests cover ordered shorthand/grouped chains, values, empty groups,
newlines, attachment, recovered findings, prior errors, opaque handoffs, nested
body obligations, atomic buffers, and workspace reuse. Stress cases include 2,000
shorthand groups, 2,000 value groups, 2,000 nested attributed blocks, and 2,048
generated body streams. Calls run under the fixture's panic allocator; every
published result crosses immutable syntax storage validation.

Twenty-nine original corpus additions comprise four exact-output runtime cases,
five successful checks, and twenty intended rejections. They exercise required
results and cold/link metadata, initializer call effects, empty chains, generic
procedures, final newline/trailing comma rules, enabled 'using', invalid attachment,
names and values, duplicates, and checking provenance. Negative expectations bind
the intended message to exact LF byte offset, line/column, and severity. Full
reference streams remain available and participate in differential comparison.

The reference rejects invalid attribute syntax inside an unused generic body.
By contrast, an inappropriate require-results attribute on a nested procedure is
accepted in an unused generic body, then rejected upon instantiation. Required
grammar checking and semantic instantiation checks must therefore remain separate
from default liveness. Duplicate diagnostics also depend on attribute processing
order: preserve written order and provenance for explicit semantic resolution.

Applicability, value types/constness, private/link/export/result-use policy, custom
metadata, feature policy, duplicate processing order, and generic checking timing
remain semantic responsibilities. Deferred-declaration restrictions must account
for the wrapper. Runtime cases retain call effects but do not prove ABI encoding,
export/root retention, alias optimization safety, or emitted-code DCE.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar context. No upstream code or fixtures were copied. Verification
passes 18 component checks, 272 compiler tests, 25 tooling tests, and 455 reference
cases. Evidence stays under ignored artifacts. Candidate compatibility remains
unmeasured; no compiler CLI, semantic checker, or emitter is supplied here.

## Next sequence

File-level attribute attachment now retains ordered groups and independent value
regions; see `file-attributes.md`. Foreign grammar, statement/type directives,
complex mixed fields, and full compilation-unit policy still require consumers.
Local body success is not file parse success. Establish owned semantic values and
explicit applicability/checking provenance, typed IR with default first-class
reachability/DCE, and explicit
target/ABI input before direct encoding. Keep observations independent of policy.
