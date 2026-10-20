# Unroll iteration syntax and expansion provenance

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required syntax/type/value
checking, instantiation/selection and expansion provenance, input evaluation,
iteration/defer effects, traps, roots, dependencies, and address escapes.

## Implemented boundary

Statement entry retains '#unroll', optional parenthesized arguments, 'for',
zero-to-two plain binding names, 'in', input, and braced/'do' body through
`Unroll_For_Statement`. Optional argument and name lists stay distinct from
absent syntax; no synthetic discard bindings or expansion amount is invented.
Arguments use value grammar and ordered named entries; keys require identifiers.
Explicit parentheses need an argument, comma separators, and a closer, with a
trailing comma/final synthetic newline permitted. Argument semantics stay separate.

`PAR128` covers argument-list constraints, `PAR129` named keys, `PAR130` missing
'for', `PAR131` binding shape/count, and `PAR132` missing 'in'/input. Recovery keeps
written names and can omit missing children. Inputs have local range/header/
membership context; grouping isolates ordinary value rules and composite inputs.
Unknown arguments/inputs/bodies hand off the whole selection, discard provisional
findings, and preserve prior errors. Value/type/header and label forms retain
their existing opaque obligations.

Shared loop-body construction preserves braced/'do' roles. The 'do' line anchor
uses the actual 'for' token, not the hash before multiline arguments. Foreign file
placement checks braced and 'do' bodies; procedure placement retains its own
context. Ordinary/unroll loop and conditional 'do' validation follows wrapper target
roles, so a checking directive cannot hide a block from the non-block rule.
Checking policies permit unroll loops; reverse attachments do not. Attribute,
foreign direct-item, and defer constraints remain independent. Nested procedure
bodies stay counted grammar regions and consume separate artifacts.

All parsing is iterative and allocation-free, with the existing four explicit
scratch allocations, capacity bounds, call-only immutable borrows, exact sizing,
failure-atomic output, deterministic recovery, and cancellation between calls.
No public API, owner, dependency allowance, global context, host default, constant
evaluation, or loop expansion was added.

## Evidence and semantic obligations

Eight parser tests cover child order, omitted/explicit arguments and bindings,
named/list rules, malformed headers, local input/body context, multiline 'do',
checking/foreign/attribute/defer constraints, handoffs, prior errors, nested bodies,
exact capacities, and scratch reuse. Panic-allocator calls parse 2,000 nested loops
and 1,024 generated streams. All published results cross immutable storage validation.

Two driver tests compose independent procedure/body artifacts, retain authentic
origins and decoded argument/bound/body digits after source/tree/scratch cleanup,
and keep malformed numeric arguments as independent literal findings.

Seventy-one original corpus additions comprise twenty-one accepted checks, nine
exact-output runtime cases, and forty-one intended rejections. Negative
expectations bind message, severity, and LF byte/line/column on one diagnostic;
complete compiler streams remain strict comparison inputs. Runtime cases preserve
inclusive intervals, zero bindings, values/indices, Unicode strings, empty constant
arrays, per-iteration defer order, one-time array/slice-producing calls, and count
remainders for runtime-length slices.

Local probes distinguish eager syntax (empty arguments, malformed named keys,
excessive bindings) from amount, argument applicability, and input/type validation.
Named arguments are rejected when checked but can remain unchecked in inactive
'when' or unused generic bodies. The amount must be a positive constant integer;
an amount does not waive constant interval requirements. Full slice iteration and
map iteration have separate capability constraints; an explicit amount permits
the exercised runtime-length slice cases. Ordinary break/continue statements
remain syntax until unroll-specific semantic validation rejects their applicability.

A valid empty constant array still receives static body checking. Do not infer
diagnostic suppression from zero expansion instances. Array/slice-producing calls
in the runtime evidence execute once; written input must not be cloned as repeated
effects. Preserve expansion/checking provenance and defer scopes before default
liveness. Runtime output alone cannot prove emitted dead work was removed.

## Checking semantics

Unroll headers check like `for` headers through the shared iteration
entry with bindings declared from `Name_List` children (absent
bindings only evaluate the input). The optional amount validates
first: second and named arguments report at their own spans, while a
single positional amount must be a constant integer of at least one,
quoting the written spelling for variables and non-integers and the
folded value below one. Bodies walk without holding loop depth under
an inline marker, so unlabeled `break` and `continue` report the
inline restriction at the keyword without diverging, while labeled
branches resolve to enclosing labels and returns, defers, and nested
unrolls check normally. Argument, header, and body findings all
report; expansion itself stays lowering work. Two semantic tests,
nine driver tests, and eleven corpus regressions pin amounts,
branches, body checking, and clean iteration.

## Input restrictions

Unroll inputs restrict to arrays, strings, and enums behind
distinct bindings without pointer dereference; maps, slices,
bit sets, and anything else report at the input
(`Cannot iterate over 'm' of type 'map[int]int' in an '#unroll
for' statement.`). Multi-result calls never splat in unroll
headers: they take the single-value shape and skip the body.
Rejected inputs with `for`-valid kinds continue so names declare
and bodies walk; invalid inputs skip the body. Nil routes as
untyped nil so the header reports. Three driver tests and four
corpus regressions pin map/slice/splat rejections and clean
arrays.

The [official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary context alongside local reference probes. No upstream code or
fixtures were copied. Verification passes 18 component packages, 350 compiler
tests, 25 tooling tests, and 842 reference cases. Raw evidence stays ignored.
Candidate compatibility remains unmeasured; no compiler CLI, semantic checker,
reachability analysis, or machine emitter is supplied by this milestone.

## Next sequence

Expand call-policy directives, file declaration grammar, and complex mixed fields
before complete compilation-unit authorization. Establish owned semantic values,
explicit checking/input/expansion provenance, typed IR with default first-class
reachability/DCE, and a selected target/ABI before machine encoding.
