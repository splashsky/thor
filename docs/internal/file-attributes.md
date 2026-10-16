# File attributes and independent grammar obligations

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve required checking, explicit
roots, dependency and instantiation provenance, effects/traps, and address escapes.
Attribute spelling and apparent initializer effects cannot establish roots or
removal permission without the selected reference's semantic policy.

## Implemented boundary

File outlining now retains ordered attribute chains through `Attributed_Declaration`
instead of splitting standalone attribute lines from their declaration. The wrapper
contains an `Attribute_List` and an ordinary `Value_Declaration` or
`Import_Declaration`, preserving their existing layouts and binding names. Foreign
blocks and imports remain whole `Region` children with explicit grammar obligations.
These wrappers change traversal: consumers cannot assume every declaration is a
direct file child or treat metadata names as bindings.

The list shares the body grammar's shorthand/grouped structure. Groups retain '@'
and one shorthand name or a parenthesized argument list. Entries retain names,
optional '=', and independent `Value_Region` children. Outlining checks entry/list
structure and delimiters without parsing value expressions or applying attribute
policy. A clean outline can contain invalid expression grammar. Each value needs
its own ordinary-context expression parse with ranges disabled, diagnostics,
literal decoding, and nested body/opaque-region obligations. No complete-file
grammar authorization is introduced.

Synthetic separators connect groups and their declaration. Commas, trailing commas,
and final synthetic newlines before ')' preserve list boundaries. Explicit
semicolons break attachment through an `Empty_Statement` with a finding, leaving
the following declaration independent. The list excludes the final connecting
separator; wrappers exclude the attached declaration's terminating separator.
Nested delimiter tracking keeps commas and braced procedure bodies inside values,
including next-line bodies. An unterminated nested value may retain the file tail.
Recovery retains invalid names or attachments and never invents source tokens.

`PAR105` through `PAR108` report attribute structure and attachment constraints.
Missing values use `PAR013`; nested delimiter findings retain `PAR011`/`PAR012`.
The existing outline APIs, caller-owned token-index scratch, token/count bounds,
two-pass exact sizing, failure-atomic publication, upstream error propagation,
immutable call-only inputs, and deterministic cancellation between calls remain.
No recursion, allocation, dependencies, policy flags, target defaults, or public
procedures were added. Parent ranges are finalized before publication returns;
no mutable syntax tree or cross-stage patching is exposed.

A top-level 'where' inside a value introduces constraint commas outside delimiter
groups. Structural scanning cannot classify them as attribute separators. Such a
group retains its entire parenthesized contents as one `Region` instead of an
argument list. This handoff occurs before publication, keeping exact capacities
safe, retaining delimiter findings, and avoiding guessed entries or false errors.
It carries an independent attribute/value grammar obligation; following groups and
the declaration still attach normally. A driver must collect these regions as
well as value regions, foreign regions, and all other grammar obligations. The
attribute-group entry now discharges each such region into entries and parsed
values without guessing boundaries; see `attribute-groups.md`.

## Evidence and semantic obligations

Eight parser tests cover attachment roles, constraint-comma handoffs, nested
values and next-line procedure
bodies, imports/foreign regions, malformed names/values/separators/attachments,
uninterpreted policy, upstream errors, exact capacities, and recovery. Stress
cases include 300 shorthand groups, 300 nested value delimiters, and 512 generated
file streams. Measurement/publication run under a panic allocator, and every
produced outline crosses immutable storage validation.

Two driver tests compose file metadata/initializer regions with separate expression
artifacts through exact source/span/full-stream ranges. They retain independent
tree-local IDs, nested procedure-body obligations, and caller-owned literal digits
after outline, source, and scratch cleanup. A structurally clean but invalid
metadata expression still produces its required expression finding.

Twenty-seven original corpus additions include five exact-output runtime cases,
eleven accepted checks, and eleven intended rejections. Negative expectations bind
the intended message, severity, and LF byte/line/column position on the same
diagnostic. Full reference streams remain strict comparison inputs. Cases cover
import/foreign attachment, shorthand chains, empty/trailing/newline groups, custom
attribute configuration, declaration-specific policy, duplicate processing order,
invalid attachments, and unused ordinary procedure checks.

The selected reference accepts registered custom attributes on variables and
constants. It can leave custom values unchecked, including an unresolved call;
a metadata call does not run as a variable initializer. Unknown attribute names
are rejected without registration. These are attribute-specific policies, not
permission to suppress all metadata checking. Duplicate groups retain written
order even though the reference diagnoses the outer group after processing the
inner one. An inappropriate required-results attribute on an unused ordinary
procedure is still checked.

Runtime cases preserve retained global initializer order and effects. A separate
unused file variable with an effectful initializer produces no effect in the
selected reference. Default liveness therefore needs semantic initialization
dependencies and roots; conservatively treating every written file initializer
as a runtime root would also change behavior. Output evidence does not prove
physical code removal, export retention, or ABI correctness.

Local probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar context. No upstream code or fixtures were copied. Verification
passes 18 component checks, 282 compiler tests, 25 tooling tests, and 482 reference
cases. Raw evidence stays in ignored artifacts. Candidate compatibility remains
unmeasured; no compiler CLI, semantic checker, or emitter is supplied here.

## Next sequence

Foreign headers and path grammar now have an explicit entry; see
`foreign-declarations.md`. Foreign-body grammar is covered in `foreign-bodies.md`.
Expand file/import/path policy, directives, complex mixed fields, and complete
compilation-unit authorization.
Retain independent grammar/literal findings and explicit semantic applicability,
checking, initialization, and dependency provenance. Establish typed IR with
default first-class reachability/DCE and an explicit target/ABI before direct
machine encoding. Keep observations separate from semantic decisions.
