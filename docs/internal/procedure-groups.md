# Procedure groups and overload membership

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve written group membership,
source order, required diagnostics, and overload-resolution inputs. Member
spelling does not authorize skipping semantic checks or removing procedures.

## Implemented boundary

Value-context `proc` followed by `{` on the same line now parses into an
ordered `Procedure_Group` node instead of handing off the whole selection. The
node keeps the `proc` operator and its entry expressions in source order with
authentic spans and raw origins; no list wrapper, overload order, or resolution
result is invented. A newline between `proc` and `{` keeps ordinary signature
grammar, and type-context groups keep the whole-selection handoff with prior
errors preserved. Entries are ordinary value expressions without range
permission; identifier and selector entries are valid members, grouped names
stay transparent, and every other classified shape links verbatim with no
eager finding while remaining visible in order.

Entry lists own their comma/newline policy: trailing commas and a final
synthetic separator before `}` are allowed, while entries on separate lines
still require commas. `PAR135` identifies missing entries,
missing closers, and separator violations; empty groups and
classified non-name entries stay silent for the checker, and
`PAR136` identifies only entry shapes the checker never
classifies. Duplicate entries stay visible without an eager finding, since
overload identity and previous-use checking are semantic obligations with
declaration/instantiation timing. Recovery retains every written entry and
never invents members or source bytes. Membership validity (empty groups,
invalid entries, duplicate members, undeclared names, illegal positions)
checks in the driver under `SEM030`; see the membership-validation
probes below.

The existing iterative workspace retains its four explicit allocations, bounded
scratch, immutable call-only borrowed inputs, no retained source views,
allocation-free measurement/publication, and atomic output failure. No public
API, component, dependency allowance, overload policy, or target default was
added. Nested procedure bodies remain counted independent regions. The driver
associates group entries through source/span/full-stream ranges without
sharing tree-local IDs.

## Evidence and checking timing

Seven parser tests cover operator/entry layouts, spacing and trailing-comma
forms, multiline lists, grouped and selector entries, type-context handoff,
invalid entries and separators, unclosed groups, inherited errors,
whole-selection handoff, atomic buffers, and workspace reuse. Stress coverage
includes 2,000 flat entries and 2,048 generated streams in both entry modes.
Published outputs cross immutable syntax storage validation. A separate driver
test covers entry order and raw provenance.

Nine original corpus additions comprise four successful checks, one runtime
case exercising overload resolution across `int` and `f32` members, and four
intended rejections. They cover calls through groups, trailing commas,
multiline lists, selector entries, empty groups, call and non-procedure
entries, and duplicate members. LF source offsets are explicit; raw reference
streams remain available and are never normalized to hide differences.

Reference probes establish the boundary: same-line braces, accepted spacing
and trailing commas, strict comma separation with trailing-newline tolerance,
empty-group and separator rejections, entry classification, deferred membership
and duplicate checking, and no `where` clause on groups. Local
system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`140E3801…5753BE49`). Verification passes 18 component checks, 367 compiler
tests, 25 tooling tests, and 862 reference cases. Evidence stays under ignored
artifacts. Candidate compatibility remains unmeasured; no compiler CLI or
emitter is supplied here.

Overload resolution, ambiguity, and call mapping for concrete
members resolve through silent semantic trials with rollback and
unique-best ranking; generic members stay on the unchecked path.
Effects, traps, roots, and default reachability/DCE decisions stay
deferred to later seams with explicit declaration/instantiation
provenance.

## Membership validation

Some seventy reference probes (`dev-2026-10-nightly:84bc3fc`) establish the
driver's membership rules. Only constant declarations are legal group
positions: inferred, typed, and body positions report `Illegal use of a
procedure group` at the literal span and skip member validation, while
empty groups always report `Expected a least 1 argument in a procedure
group` zero-width at the `proc` keyword. Non-identifier entries report
`Expected a valid entity name in procedure group, got <kind>` at the
entry span (zero-width for procedure literals) with `call expression`,
`basic literal`, `parentheses expression`, `procedure literal`, `unary
expression`, and `binary expression` nouns; anything else keeps the
grammar's eager finding. Boolean keywords, nil, constants, and types
report `Expected a procedure entity`; variables with procedure types
(including generic members) route, variables with other recorded
types report `Expected a procedure, got <type>` with the
reference spelling (builtins, arrays, slices, pointers, maps,
brace-list unions, and nominals by first type-name with aliases
resolved; unrenderable types keep the entity shape), and groups
naming groups report the `identifier` shape (illegal-position
groups instead carry invalid types). Variables whose symbol type
was never recorded (array, slice, and enum-literal shapes today)
stay silent as unknowable; that recording gap belongs to the
declaration box. Later duplicate occurrences report ``Previous use of `name` in
procedure group`` and collapse for routing, so duplicate groups with a
single unique member still check calls; undeclared members report the
ordinary undeclared shape and poison routing. Qualified members are
legal but stay unresolved while imports do. Single-member routing,
forward declarations, and self-cycles (silent stall, no hang)
compose unchanged. Multi-member trials select a unique best
survivor (hard failures, then close failures, then score) and
answer its procedure type as the winner; zero survivors and
hard-tied survivors report the no-match diagnostic, clean-tied
survivors the ambiguous diagnostic, and the winner's type flows
into value positions exactly like a direct call (void winners
report through the shared result-use shape). Generic members
stay unchecked and excluded from trials; defaulted and composite
members trial with rendered signatures.

Composite goals in calls (twenty-two `/tmp/thor-sub7` probe
rounds): single values splat toward fixed array goals with the
element conversion rules, so `p(1)` accepts against `a: [4]i32`
while fractional values fail without truncation, slices never
splat, and typed values must equal the array or its element;
splat fits score past the element conversion so exact scalar
matches win. Conversion failures toward enum, fixed array, slice,
and struct goals report the legacy `Cannot convert untyped value`
shape; maps, pointers, and other goals keep their own shapes with
reference spellings for composite goals. Candidate signatures
render defaults verbatim from recorded source text (`b: i32 = 7`,
including `0x10`, `2.50`, and `1_000` spellings) and composite
types (`[4]i32`, `[]string`, `^i32`); blank-named defaulted
parameters render bare without their default. The no-match
diagnostic lists display-filtered members: with a typed composite
or nominal first argument only identical-first-parameter members,
otherwise members whose first parameter could take the first
argument (scalar, pointer, distinct, and polymorphic goals),
falling back to every member when the filter empties; calls
without arguments list every member. Expanded call arguments own
scratch-stable folded spellings because later literal decoding
reuses the volatile digit/string buffers (this fixed a garbage
`got` tail on multi-argument string failures). Thirteen corpus
regressions (1138 cases). Open follow-ons:
expected-result-type-directed resolution, and non-leaf argument
values (conversions and composite literals evaluate through
unchecked paths).

Pointer-argument suggestions (nearly ninety `/tmp/thor-s3`
differential cases against `dev-2026-10-nightly:84bc3fc`): when some
member would take
a positional argument's address, the no-match head names that
mismatched argument (`mismatched argument #<n> in call to '<name>'`)
at the argument span and a suggestion block (`\tSuggestion:`,
`\t\t<name>(<args with & on the target>)`) replaces the
argument-type lines ahead of the candidates. The scan takes the
first positional slot (positional order, so named arguments never
shift it) where a concrete member's parameter is a pointer whose
element the argument converts to exactly: typed arguments by
identity (distinct types never equal their base), untyped constants
by exact representability through the shared conversion rules
(untyped bools toward integer goals count via the Close kind;
fractional floats never suggest), named arguments never trigger,
and early-named bindings still report by positional slot. Named
arguments keep their `name = ` prefix in the composed line. A
typed non-constant addressable direct argument (a variable or a
field/index/deref chain over one, vouched by the driver) against a
pointer goal naming exactly its type hints ``&<spelling>`` on the
assign diagnostic; constants, call results, and compound
expressions never hint, and untyped values keep the conversion
shapes. Unevaluated arguments (unsupported `&`/deref shapes) carry
no type: their bullets are omitted and display falls back to every
member, so the diagnostic renders instead of failing the pipeline
(this fixed the `check pipeline failed` tool failure on
address-of-literal group calls, which report the clean-tie
ambiguous shape). Fourteen corpus regressions (1167 cases).
Deliberate deltas needing later boxes: `^rune` member resolution,
whole float literals (the rational constant model rejects reduced
denominators, failing the pipeline before any call runs), and
`untyped rune` bullets rendering as `untyped integer`. Closed by
the addressability box: address-of evaluation itself (`&v` for
mismatched goals, `&` on constants/nil/literals, and the
strip-`&` hint), `^`-misuse and deref/index argument evaluation,
and distinct pointer bullet spellings (`the operand type` now
renders `^int`).

Generic member trials (nine `/tmp/thor-s2` probe rounds): the
driver trials length-free generics silently (arity pre-checks
block, lengthful records stay blocked, inference into discard
buffers classifies clean/failed/blocked) and the semantic
selection ranks them with the concretes: a clean concrete winner
beats everything (declaration order decides the indistinguishable
both-clean case); without one a clean generic wins and finishes
through the shared inferred path with instantiation walks, so
winner body findings surface and losers never walk; without
either, failed generics cancel concrete surfacing and several
hard failures never surface (a lone concrete failure rechecks
only with no failed generic). Generic signatures render `$`
patterns verbatim with bare-name polymorphic results. Six
semantic and six driver tests with fifteen corpus regressions
(1153 cases). Open follow-ons: direct generic non-arity findings
stay silent (only arity surfaces there), the operator
string-concat operand shape/span, and the redeclaration
end-column nit with its recovery cascade.

## Next sequence

Mixed shared-name/named/unnamed field forms and file-level declaration grammar
come next, then the remaining keyword/directive inventory audit and full-unit
authorization. Keep grammar, checking timing, liveness, and observability as
separate, reviewable seams.

## Written overload signatures

The semantic artifact can own one caller-rendered signature per procedure type,
including across forks; group-signature rendering uses it when supplied. The
signature producer is still required in the driver, along with differential
corpus cases. Artifact records alone do not change frontend diagnostics.

Reference probes against `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`)
show that candidate notes retain written aliases, parenthesized types, grouped
parameter and result names, expression syntax for array lengths and defaults,
and nested type syntax while normalizing whitespace and removing comments.
Procedure calling conventions and tags are omitted. `#no_alias` and `#any_int`
are retained, while `#by_ptr` and `#no_capture` are omitted. Multiple unnamed
results print with a leading colon for each result. Nested procedure, struct,
union, map, slice, and array types need their own punctuation rules. These
observations require focused regressions before enabling the producer, and do
not establish compatibility for unprobed syntax or generic signatures.

Concrete, non-defaulted signatures using identifier, pointer, slice, array,
variadic, or parenthesized type tokens now preserve written aliases and grouped
parameter/result names in overload notes. More complex type and default
expressions, prefixes, and generic signatures still need source-aware rendering.

Concrete group candidates with multiple results now participate in overload
selection; the selected procedure supplies all results to the existing value-list
checks. Focused comparisons cover both winners, ambiguity, and count mismatch.
