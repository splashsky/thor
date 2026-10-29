# Basic directives, calls, and compile-time checking provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required compile-time checking,
input/configuration dependencies, source/caller/branch metadata, effects/traps,
roots, retention reasons, and address escapes independently of apparent usage.

## Implemented boundary

Expression and type entries retain seventeen basic spellings: '#file', '#directory',
'#line', '#procedure', '#location', '#caller_location', '#caller_expression',
'#branch_location', '#assert', '#panic', '#defined', '#config', '#exists', '#load',
'#load_hash', '#load_directory', and '#hash'. `Basic_Directive` owns hash/name
syntax roles; calls use the ordinary callee/argument layout. Neither bare syntax
nor a clean call establishes semantic validity or a resolved value/type.

Existing calls, named/spread arguments, selectors, subscripts, operators, local
newlines, signature defaults, and type bounds retain their own grammar. A basic
directive does not directly act as a composite literal's type. Unknown/ambiguous
directives retain whole-selection handoff, discarding provisional findings while
preserving upstream errors. Earlier handoff tests use an explicit opaque operand
instead of query spellings that now have grammar; assertions are not weakened.

At statement entry '#assert' and '#panic' require an immediate call and end at its
closing parenthesis. The private child frame carries this call boundary without
leaking it into argument expressions, nested calls, later statements, or workspace
reuse. `PAR121` reports a missing opener. Ordinary separator recovery diagnoses
following operators/postfixes; a parenthesized expression follows ordinary value
grammar. Other statement directives remain whole-body obligations. Direct foreign
item restrictions still reject an assertion expression statement; foreign conditional
branches retain their distinct context and checking provenance.

No public API, owner, dependency allowance, target default, or allocation site
changes. Existing four-allocation scratch ownership, exact measurement, size
bounds, failure-atomic publication, cancellation, and call-only source borrows
remain intact. All parsing is iterative and allocation-free. Grammar performs no
filesystem/environment access, metadata substitution, assertion evaluation, or
configuration lookup. Later semantic composition needs explicit injected input
capabilities and owned dependencies instead of hidden compiler context.

## Evidence and semantic obligations

Direct non-boolean literal conditions resolved by the operand evaluator and
`nil` conditions report the reference's
constant-boolean diagnostic in named ordinary `proc()` bodies. The first
condition checks before an optional second positional operand. Thirteen
file-mode probes matched, including hex, underscored integers, floating-point,
rune, string, `nil`, and direct statements after a return. Imaginary and
multiline literal handling remains separate. A forward local constant assertion
exposed a body-walk deferral gap. Direct single-name, unannotated boolean literal
constants now resolve before earlier body uses, including nested procedures and
simple aliases, when no visible, potentially selected, or body-written name can
shadow the literal spelling. Assertion identifiers now check this direct body
constant form with a printable-ASCII call and bounded name/message spellings;
other identifier forms and forward constants retain their own obligations.
Ninety-six boolean-forward-use and shadowing probes lost no previously
matching reference comparisons; seventeen cases changed to matching results. Existing
diagnostic-recovery differences remain in branches and after returns.

Single-file package checking additionally proves exactly one direct boolean
literal constant and one `#assert` of that name, in either order. Eighty-five
package-format probes matched; seventy-four file-mode scope and edge probes
introduced no lost matches and improved twenty-five. Longer names and messages,
other assertion operands, and more complex package bodies retain their separate
checking obligations.

Visible declarations can shadow the boolean spellings: ordinary identifier
evaluation resolves the binding before the builtin, and direct `#assert`
operands with those spellings check the resolved constant or report the
constant-boolean error before a second positional operand. Across 318
reference/baseline/candidate probes, 265 matched after this change versus 218
before, with no lost matches. `nil` now likewise resolves visible declarations
before the builtin value in ordinary expressions. Across 152 declaration-order
and use probes, 104 matched the reference versus 38 before, with no lost matches.
Assertions additionally accept `nil` when it names the direct body's unique,
unannotated single-name constant initialized by an unshadowed boolean literal;
the package proof admits the same single-declaration form. A 166-case audit
matched 89 cases versus 64 before, with no lost matches. Other shadowed `nil`
assertions, cyclic declarations, and mixed named assertion arguments remain
separate obligations.

Direct single-name, unannotated local constants initialized by canonical
decimal integer spellings of at most 18 digits now resolve before earlier body
uses. A 160-case declaration-order and use audit matched 144 cases versus 111
before, with no lost matches. Other integer spellings and general forward
constant dependencies retain their own obligations. A zero constant converted
to `bool` still lacks the reference's `false` suggestion.

The single-file package proof admits direct `nil`, integer, float, rune, string,
and raw-string conditions with printable-ASCII literal spellings that contain no
backslash. For non-boolean conditions, an ignored identifier, integer, or rune
second operand is also proven. Twenty-two package-mode operand/message probes
matched the reference; imaginary, multiline, non-ASCII, and escaped literal
conditions stay outside the proof. Reference JSON diagnostics for very long
conditions can omit the message, so the proof limits non-boolean literal
conditions to 1024 bytes; this boundary matched in integer and string probes.
Float exponent spellings remain outside the proof because the reference rejects
some large positive exponents lexically before assertion checking.

Empty `#assert()` and calls with one or two named arguments now report the
measured reference diagnostics in ordinary `proc()` bodies when the call
spelling is printable ASCII. Named operands are not evaluated; unused
procedures, runtime-false branches, and direct statements after a return still
check. Inactive `when` branches do not. Other arities and mixed forms retain
their separate checking obligations.

The single-file package proof also admits direct empty calls and single named
boolean-literal calls, while still excluding unchecked argument forms. It rejects
non-ASCII or multiline call spans: a reference probe found a different end-column
for a Unicode comment inside an assertion span. Twenty-five ordered pairs of
supported assertion forms matched the reference in package mode.

Literal-boolean assertions now accept a second direct string or raw-string
literal whose written bytes are printable ASCII, retaining the written form
in a false-assertion diagnostic. File-mode comparisons matched ten measured
message spellings, including escapes. A Unicode message exposes a distinct
reference end-column rule and is not included in this slice. Package checking
also accepts direct printable-ASCII message literals without backslashes;
escaped or non-ASCII message spellings retain the package guard. A package-mode
audit matched the reference for 186 individual printable message characters.

Single positional boolean-literal `#assert` calls in named ordinary `proc()`
bodies evaluate to untyped booleans. False calls report their enclosing name,
including unused procedures, runtime-false branches, and direct statements
after `return`; inactive `when` branches stay unchecked. Assertions in other
signatures, generic instantiations, nested unreachable constructs, and other
argument forms retain separate obligations. Package-mode directives remain
guarded except for direct literal assertions in the sole file declaration's
entry body, containing no other statements and no hashes outside that body.

Bare `#assert` values now report the reference's call requirement at the hash
token. Eight isolated file-mode probes matched for assignments, parentheses,
file declarations, conditions, defaults, binary expressions, local declarations,
and whitespace. Direct assertion calls retain their existing separate checking
obligation; nested bare directives inside an unchecked call remain unverified.
The probe used `dev-2026-10-nightly:84bc3fc`, SHA-256
`19E23DBE5153CBB317E3EFDAC1A43951A524E775AC9054DCB937FEC48B8F2D5B`.

Eight parser tests cover all spellings and child roles in value/type entries,
ordinary call/postfix/newline contexts, signature defaults, array bounds, required
statement call boundaries, semantic obligations, foreign contexts, whole-selection
handoffs, prior errors, exact node/message capacities, and scratch reuse. Panic-
allocator calls include 2,000 nested directive calls and 1,024 generated streams.
Every published artifact crosses immutable syntax storage validation.

Two driver tests retain separate signature/body artifacts, exact source/range/raw
origins, and decoded configuration/path bytes after source/tree/scratch cleanup.
A Unicode escape overflow remains a separate literal finding after clean '#load'
grammar. Parsed paths do not authorize or perform an external read.

Forty-seven original corpus additions comprise nineteen accepted checks, five
exact-output runtime cases, and twenty-three intended rejections. Negative
expectations bind intended message, severity, and LF byte/line/column position on
the same diagnostic; full compiler streams remain strict comparison inputs.
Runtime cases verify source/caller metadata, caller expression text, defined-name
queries, configuration defaults/overrides, exact loaded contents, existence tests,
hash equivalence, and directory contents. Original text assets travel with fixtures.

Local probes show false assertions are checked in unused ordinary procedures and
runtime-false branches. Unused generic procedure checks can be deferred; inactive
'when' assertions are skipped. Missing '#load' input is likewise diagnosed in an
unused ordinary procedure but not an unused generic or inactive 'when' body.
Selected foreign 'when' assertions are checked, even though earlier foreign probes
showed ordinary calls there can be ignored. Preserve these distinctions before
constructing checking, effect, root, or input dependency edges.

Arity, named-argument restrictions, constness, identifier/selector roles, valid
types, source metadata policy, caller default scope, deferred branch scope, hash
algorithms, external paths, and configuration identity require semantic validation.
'#location' requires a call; '#line()' is invalid despite normal call grammar.
Syntax must not guess purity or unconditional execution from these spellings.

The [official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
and [official expression checker](https://github.com/odin-lang/Odin/blob/master/src/check_expr.cpp)
provide primary context alongside local reference evidence. No upstream code or
fixtures were copied. Verification passes 18 component packages, 320 compiler
tests, 25 tooling tests, and 651 reference cases; raw evidence stays ignored.
Candidate compatibility remains unmeasured. No compiler CLI, semantic checker,
reachability implementation, or direct machine emitter is supplied here.

## Next sequence

Checking-policy attachments are covered in `checking-directives.md`.
Expand other expression/statement directives, file declaration grammar, and
complex mixed fields before complete compilation-unit authorization. Establish
owned semantic values, explicit input/checking provenance, typed IR with default
first-class reachability/DCE, and a selected target/ABI before machine encoding.
