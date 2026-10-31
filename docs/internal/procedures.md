# Procedure signatures and body obligations

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Signatures, default values, conventions,
and all body tokens retain source order and raw provenance. Parsing does not
remove bodies, evaluate defaults, choose ABI defaults, or infer effects, roots,
control flow, or liveness. Semantic analysis must preserve reference-required
checking and expose dependencies, effects/traps, and retention reasons before
default liveness transformation or direct machine emission.

## Implemented boundary

Procedure types and signature structure now use the existing iterative grammar
workspace. Named/multiple-name and unnamed parameters, typed/inferred defaults,
single-name 'using' parameters, variadic types, optional convention strings,
single/multiple/named/empty results, result defaults, and diverging markers retain
explicit syntax. Default values and convention strings compose with the separate
literal seam. No new allocator, owner, production dependency, implicit ABI policy,
or global grammar mode was introduced. Parsing and measurement allocate nothing;
all four explicit workspace allocations retain failure-injection coverage.

List-local comma/newline rules remain independent of outer grouping. Types retain
annotation newline rules, and defaults establish their own value-expression
context. Default values need a single name; variadic parameters cannot repeat or
be results; following parameters need defaults. Results cannot use 'using', and
procedure fields cannot have structure tags. `PAR036` through `PAR044` identify
signature lists, delimiters, separators/colons, defaults, variadics, tags, body
extent, and result-prefix constraints. Existing name-list findings are reused.

Procedure literals preserve a parsed signature and a token-only body `Region`.
Only brace extent is scanned, including nested braces; statement grammar and
other delimiter checks remain separate. Empty bodies still count as obligations.
The expression/type result can now have a nonzero handle and positive region
count. Multiple literals contribute independent regions. A body region requires
statement/body grammar; parsing its braces as a composite value is not validation.
Signature errors and prior findings remain visible alongside body regions.
A '---' marker is explicit syntax with separate foreign-definition checking.

Type directives and mixed unnamed-to-named field forms still hand off the
entire selection. That handoff discards provisional nodes/findings and replaces
any body regions with one counted region while preserving prior errors. Body
presence never conceals a known signature error or authorizes semantic use.
Value-context procedure groups now parse into ordered `Procedure_Group` nodes;
see `procedure-groups.md`. Only type-context groups keep the handoff.
Constness, name/type checking, convention validity, file feature policy,
foreign declarations, return checking, overload resolution, and argument
mapping remain semantic/driver obligations.

## Evidence

Procedure values used as their own parameter or result types now report the
type-use finding; recursive procedure type aliases remain distinct. An initial
80-case single-file audit improved from 0 to 60 exact matches without lost
matches. Follow-up handling distinguishes a same-named poisoned parameter in
result position and preserves `#any_int` findings on renderable composite self
types and `#no_capture` findings on bare self types. Direct dynamic-array
parameters also recover self-type findings through the signature walker.
A 112-case follow-up across prefixes, self-type wrappers, parameter names, and
result forms improved by 23 exact matches with no lost matches (91 total).
A subsequent result-shadowing correction matched all 112, improving the
remaining 21 cases without lost matches.
A 96-case dynamic-array audit improved by 48 matches with no lost matches,
matching all 96 combinations tested.
A further 120-case audit of unprefixed and other prefixed dynamic-array
parameters improved by 48 matches with no lost matches (96 total); unresolved
non-self element names now use signature recovery as well. Independent body or
sibling-parameter findings after a missing element are checked with an untyped
parameter stub. Diagnostics that require the dynamic parameter's type, such as
field access and assignment, remain incomplete. Resolved dynamic elements can
continue through the same stub after a reported `#any_int`, `#no_alias`, or
`#no_capture` finding; other resolved dynamic parameters can still stop
checking the signature and body.
Repeating that 120-case audit matched all cases, with 24 improvements and no
lost matches.
Audits of missing-element recovery with body uses and sibling parameters matched
160/200 and 65/150 cases, gaining 40 and 45 matches respectively without losses.
An audit of resolved dynamic elements and body uses matched 340/500 cases,
gaining 40 without lost matches.
Including `#no_alias` and `#no_capture` recovery gained 60 matches without
losses in a separate 400-case audit (280 matches overall).
On the recorded `dev-2026-10-nightly:84bc3fc` reference (SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`),
compile-time assertions measured `[dynamic]int` as five `uintptr` widths with
`uintptr` alignment on `windows_amd64`, `linux_amd64`, `linux_arm64`,
`linux_i386`, `freestanding_wasm32`, and `js_wasm32`. Other targets and
alignment configurations still require evidence.
On the reference's default target, a dynamic-array parameter exposes
`allocator` but not `data`, `len`, or `cap` selectors; assigning its
`allocator` reports parameter immutability, while assigning `x[0]` is accepted.

Type resolution now checks a visible declaration before builtin fallback. A
216-case single-file audit covering builtin-name shadows, declaration order,
procedure signatures, and typed variables gained 98 exact matches without
losing any, for 144 total. Remaining cases include value-used-as-type and
self-referential type-declaration recovery.
Reporting resolved values as signature types raised the same audit to 168/216,
with 24 gains and no losses. Failed type aliases and some invalid result-type
follow-on diagnostics remain distinct recovery gaps.
File and local annotations also report visible value names as types. File
initializers with unresolved annotations now evaluate without a
conversion goal. Direct type-valued variable initializers also report the
ambiguous expression finding; parenthesized type names now render without
comments and whitespace. Bare and parenthesized type names in constant
initializers report their resolved type at the name. Pointer chains with a
resolvable type-name element report their resolved pointer type at the outer
pointer expression. Other type-valued constants, global calls, and composite conversions
still differ from the reference.
The 216-case shadowing audit now matches 192 cases, with 24 additional gains
and no losses.
An invalid-annotation initializer audit gained 84 exact matches without losses
across 168 cases, with 102 matches overall.
For type-valued initializers, a 192-case audit gained 48 matches without
losses, for 96 matches overall.
The constant-name follow-up gained 48 further matches with no losses, for
144/192 overall.
An audit of parenthesized type names with comments and spacing matched all 192
cases, gaining 128 without losses.
Multiline JSON positions matched the reference in 180/180 probes after the
renderer changed its end-column calculation; none of those probes matched before.
An invalid-annotation pointer initializer audit matched 72/240 cases, gaining
72 matches without losses. Invalid pointer-type follow-on findings gained 24
more matches without losses, for 96/240 overall. Failed aliases and some
value-used-as-type operands remain gaps.
A nested-pointer audit matched 128/256 cases, gaining 128 without losses.
Recognizing already-reported undeclared, `nil`, and `context` terminal names
gained 96 further matches without losses (224/256). The original pointer audit
retained all 104 previously matched cases.
Blank-name pointer recovery gained 24 matches without losses in an 80-case
audit, for 40 matches overall.
An audit of constant, procedure, variable, alias, and failed-name pointer
elements matched 192/288 cases, gaining 128 without losses after resolved
constant and procedure names received type-use findings.
Unshadowed boolean name recovery gained 64 matches without losses in a
256-case audit including shadowing, for 224 matches overall.
For variable initializers, retaining the ambiguous-type finding on adjacent
pointer/name expressions gained 64 matches without losses in 440 probes (88
matched overall). Trivia-free syntax rendering for spaced, parenthesized, and
nested pointers gained 264 more without losses (352/440). Parenthesized `nil`
inner spans now point at the name. A nil-pointer audit across file and local contexts matched 96/168 cases,
gaining 27 without losses.
Checking resolved constant and procedure names as pointer type elements in
variable initializers gained 128 matches without losses (224/288); failed
aliases and cycles remain distinct gaps.
Pointer chains ending in up to 18 decimal digits gained 128 matches without
losses in 352 probes (248 matched); other literal forms remain separate gaps.
Recognizing other integer-token spellings of at most 18 bytes gained 192
matches without losses in 448 probes (376 matched).
Float, single-line string, raw-string, and rune tokens gained 256 matches
without losses in 416 probes (408 matched).
Increasing the integer and text bound to 128 source bytes gained 224 matches
without losses in 480 probes (440 matched); longer tokens remain a gap.
Decoding imaginary pointer operands gained 224 matches without losses in 448
probes (408 matched); imaginary literals longer than 18 bytes remain a gap.
Single direct assignments to integer parameters now report the parameter
finding before ordinary conversion checking. An audit across parameter types,
assignment forms, invalid values, and nested blocks gained 64 matches without
losses (120/240). Compound assignments, multi-result assignments, and other
parameter types need their own checking and suggestion rules.
Including boolean and float parameters gained 32 matches without losses on the
same audit, for 152/240 overall.
Extending direct assignments to the resolved non-pointer composite and other
pointer-suggestion types gained 128 matches without losses in an audit of 340
cases (198 matched), including aliases, pointer controls, poisoned values,
compound assignments, and nested blocks. Distinct types remain separate.
Pointer and raw-pointer parameters use the reference's shadowing suggestion;
the same 340-case audit gained another 30 matches without losses (228 matched).
Following distinct wrappers for the suggestion gained 132 matches without losses
in a 300-case audit (214 matched), including distinct pointers, aliases, nested
distinct types, poisoned values, and compound-assignment controls.
One-to-one assignment lists gained 116 exact matches without losses in a
234-case audit (130 matched), including mixed targets, poisoned operands,
type values, mismatched counts, and expanded-result controls.
Checking successful single-target compound assignments gained 44 matches
without losses in 288 probes (200 matched); invalid compound operations keep
their own findings rather than reporting the parameter assignment.
Matching multi-result expansions gained 46 matches without losses in 160
probes (104 matched); count mismatches and invalid or void calls remain on
their earlier paths.
For a single parameter target, suppressing the count mismatch only when its
first expanded value can report the parameter finding gained 72 matches
without losses in 312 probes (287 matched), including locals, blank targets,
bad values, conversion failures, and extra expression findings.
Generalizing this to unambiguous multi-target/value pairing gained 60 matches
without losses across the combined 706-case audits (607 matched). Mixed lists
containing expanded and ordinary values still need separate pairing evidence.
Recording each expanded result's source-expression gate gained 154 matches
without losses in a 192-case mixed-list audit (172 matched), including bad
values, void calls, conversions, locals, blanks, and count mismatches.
Direct struct-parameter field assignments gained 32 matches without losses in
210 probes (158 matched), including aliases, distinct wrappers, pointer bases,
bad values, multiple targets, and nested controls. Selectors with trivia,
nested selectors, and compound field assignments remain separate cases.
Rendering the direct selector without source trivia gained 18 matches without
losses in 200 probes (84 matched), including UTF-8 names, comments, line
breaks, alias and pointer controls, and invalid values.
Direct compound field assignments gained 24 matches without losses in a
450-case audit (328 matched), retaining operation and conversion errors first.
Unparenthesized chains of direct struct fields gained 30 matches without losses
in 280 probes (213 matched), with pointer crossings, distinct wrappers, bad
values, compound operations, and parenthesized controls. Recursive struct
resolution and promoted fields retain separate checking obligations.
Direct fixed-array parameter indices with a single digit gained 30 matches
without losses in 168 probes (132 matched), including pointer and slice
controls, poisoned values, compound operations, and index errors. Nontrivial
index rendering, count mismatches, and invalid index recovery remain separate.
Recognizing direct literal and identifier indices gained 54 matches without
losses in 264 probes (222 matched), including hexadecimal, binary, runtime
indices, aliases, distinct arrays, pointer and slice controls, and bad values.
Rendering the index without bracket trivia gained 48 matches without losses
in 245 probes (233 matched), including comments, compound operations, and
pointer, slice, and parenthesized-index controls.
Parenthesized literal and named indices gained 84 matches without losses in
330 probes (285 matched), retaining parentheses and omitting trivia.
Unary `+`, `-`, and `~` around literal or named indices gained 120 matches
without losses in 390 probes (357 matched), including grouped forms and
pointer, slice, invalid-index, and invalid-value controls.
Handling count mismatches for direct array parameter indices gained 69 matches
without losses in 275 probes, matching all cases in that audit.
Retaining assignment checks when a failed index still has an element type
gained 81 matches without losses in 320 probes (185 matched), including bound
errors, bad values, count mismatches, and pointer/slice controls. Missing
index names and conversion wording retain separate recovery gaps.
Recovering the element type from the direct array parameter after a poisoned
index gained 54 matches without losses in 280 probes (172 matched), including
missing names, grouped indices, pointer/slice controls, and bad values.
Untyped boolean indices and slice bounds gained 58 matches without losses in
120 probes (94 matched), including false suggestions and runtime comparisons.
Explicit untyped-nil index handling gained 75 matches without losses in 264
probes (159 matched), covering arrays, slices, strings, pointer indices,
nilable and non-nilable map keys, invalid bases, and assignment recovery.
Explicit nil slice bounds gained 64 matches without losses in 196 probes
(144 matched), including both bounds, grouping, and invalid bases. That change
alone did not preserve the nil finding alongside a poisoned sibling bound.
Continuing after poisoned bounds with zero recovery gained 44 matches without
losses in 182 probes (90 matched), including two poisoned bounds, mixed nil
and boolean bounds, ordering checks, and invalid-base controls.
Checking type-valued slice bounds gained 86 matches without losses in 182
probes (146 matched), including aliases, nil and poisoned siblings, order
recovery, and invalid-base controls.
Checking type-valued indices gained 57 matches without losses in 224 probes
(154 matched), including arrays, slices, strings, maps, pointer indices,
invalid bases, and assignment controls.
Passing nil and type roles to matrix cell checking and examining both
coordinates gained 76 matches without losses in 484 probes (108 matched).
Unsupported matrix bases retain separate gaps in wording and checking order.
Recovery after a poisoned coordinate on directly resolved matrices gained 28
matches without losses in 648 probes (85 matched). An unrestricted version
regressed four pointer-to-matrix probes, so that change retained their earlier path.
Checking one direct pointer to a matrix, including a distinct matrix pointee,
gained 40 matches without losses in 126 pointer-form probes (50 matched).
The earlier 648-case matrix audit gained 78 matches without losses (163 matched).
That change left distinct pointer wrappers and poisoned coordinates on distinct
matrix pointees needing separate recovery; assignment after poisoned coordinates
can omit value-conversion findings.
Checking nonconstant scalar, array, slice, map, and string matrix bases before
their coordinates gained 324 matches without losses in 648 probes (487 matched).
That change alone left type-valued, constant, untyped-nil, and other invalid
bases with diagnostic and checking-order gaps.
Checking type-valued matrix bases before their coordinates gained 50 matches
without losses in 150 probes (86 matched), including grouping and controls.
Checking untyped-nil matrix bases before their coordinates gained 20 matches
without losses in 300 probes (156 matched), including name-shadowing controls.
Checking direct numeric and string literal matrix bases gained 60 matches
without losses in 225 probes (85 matched). Rune, boolean, named, grouped, and
composite constant bases retain distinct representation or spelling gaps.
Checking identifier-bound boolean, string, and floating constants gained 70
matches without losses in 195 probes (105 matched); named integers and runes,
grouped expressions, and composite constants keep their separate obligations.
Checking other nonconstant matrix bases before their coordinates gained 32
matches without losses in 150 probes (96 matched), with valid-matrix controls.
Checking proven non-matrix pointer bases before their coordinates gained 24
matches without losses in 120 probes (76 matched), including double pointers
and valid matrix-pointer controls.
Resolving matrix cells through distinct pointer and matrix wrappers gained 15
matches without losses in 351 pointer and literal controls (194 matched).
The constrained package proof for bodyless prefixed procedure types matched
all 32 directly probed signatures, gaining 32 matches without losses. A further
40-case probe with supporting type definitions and unresolved controls gained
28 matches without losses (28 matched); unresolved shapes stay guarded.
Admitting unnamed parameters in those bodyless types gained 32 matches without
losses in 104 probes (92 matched), preserving named and unresolved controls.
Admitting a single-digit inferred default on an otherwise empty prefixed
procedure gained 8 matches without losses in 136 probes (100 matched). Nil and
unresolved defaults exposed independent `#no_capture` and `#any_int` gaps and
remain guarded.
Direct nil defaults for the other three prefixes gained 3 matches without
losses in the same 136-probe audit (103 matched).
Direct unshadowed boolean defaults gained another 8 matches without losses in
the same audit (111 matched).
Integer signature defaults now preserve the reference's false-to-empty-literal
suggestion, gaining 9 matches without losses in 112 probes (38 matched).
Grouped/default-expression spelling and array-conversion wording still differ.
Untyped numeric zero defaults toward pointers, slices, maps, and procedures now
suggest nil: a 182-case audit gained 42 matches without losses (132 matched),
and a separate 55-case expression audit gained 30 without losses (50 matched).
Zero-default suggestions for raw pointers, strings, and cstrings gained another
24 exact matches without losses in the same 182-case audit (156 matched).
Integer-array boolean defaults now name the leaf type on conversion failure,
gaining 60 matches without losses in 176 probes (138 matched); grouped spelling
and other array defaults retain separate gaps.
A 42-case audit of typed boolean values and comparisons gained 12 matches
without losses (39 matched).
Using the innermost scalar or nil expression for grouped signature-default
diagnostics gained 71 matches without losses in 328 probes (287 matched).
Grouped compound expressions and parameter-reference recovery remain separate.
A separate typed and result-default audit gained 37 matches without losses in
96 probes (47 matched).
Parameter-reference defaults now report incompatible types before the
parameter-reference error and locate grouped names at the inner name. A
260-case audit gained 97 matches without losses (233 matched). Direct-pointer
parameter-default dereference suggestions gained another 7 matches without
losses in 125 probes (117 matched). Distinct-pointer parameter defaults gain
6 matches without losses across 249 probes (235 matched).
Cast suggestions for mismatched parameter defaults gained 15 matches without
losses across 256 probes (250 matched), including distinct types and matching
struct shapes.
Dereference and cast notes for bare non-parameter runtime names, with grouped
names located at their inner span, gained 50 matches without losses across
447 probes (387 matched). A typed-constant audit gained 8 matches without
losses across 84 probes (84 matched). Address-of suggestions for proven
addressable bare non-parameter defaults gained 5 matches without losses in
435 probes (428 matched).
Runtime compound-default conversion errors now precede the nonconstant
requirement, gaining 25 matches without losses across 445 probes (292 matched).
An aggregate and union audit gained 35 matches without losses in 112 probes
(52 matched).
Grouped runtime unary, binary, and call diagnostics now locate the inner
expression, gaining 97 matches without losses across 613 probes (450 matched).
Runtime dereference default spans now point to the outermost operator, gaining
20 matches without losses across 387 probes (297 matched). Nested invalid
dereference recovery and normalized expression trivia remain gaps.
Grouped scalar constant binary and call defaults now use the inner expression,
gaining 82 matches without losses across 682 probes (541 matched).
Simple prefix-unary default diagnostics now normalize intervening trivia,
gaining 17 matches without losses across 472 probes (416 matched).
Simple binary defaults normalize operator spacing and trivia, gaining 44
matches without losses across 454 probes (426 matched).
Nested parenthesized unary and binary operator defaults now normalize spelling;
the 518-case audit gained 97 matches without losses (487 matched), and the
bounded two-pass renderer matched the initial prototype on all 518 cases.
Untyped multi-pointer defaults now use the reference conversion head, gaining
60 matches without losses across 304 probes (296 matched).
The constrained single-file package proof now includes typed prefixed defaults
for direct digits, booleans, and nil across nine explicit type forms. A
216-case package audit gained 180 matches without losses (180 matched); float
defaults and other type forms remain guarded. A separate 288-case audit of
digits `2` through `9` matched every case, with no losses; a 192-case audit
of declaration layouts and parameter-name shadowing also matched every case.
Inferred nil defaults carrying `#no_capture` now include the reference note;
an audit gained 8 matches without losses across 54 probes (53 matched), and
the direct literal form is included in the constrained package proof.
Six additional builtin type forms gained 120 matches without losses in a
200-case package audit; a separate 192-case digit audit matched every case.
Named aliases and unions retain their guards.
Direct `typeid` parameter defaults on procedure literals now report the
type-parameter finding before evaluating the default. A 438-case file-mode
audit gained 34 matches without losses (403 matched). The constrained prefixed package proof
now admits direct `typeid` literal defaults; a 408-case package audit gained
228 matches without losses (348 matched). Other forms remain guarded.
Direct `typeid` defaults in procedure types now report during the type walk;
the 420-case file-mode audit gained 135 matches without losses (339 matched).
Recovery of independent missing types and polymorphic type syntax remains
separate; the final build matched the audited prototype across all 420 cases.
The prefixed procedure-type `typeid` default package proof gained 156 matches
without losses across 364 probes (all matched).
File-scope procedure-type aliases now report the first unresolved or non-type
signature name, preserving forward and recursive references. The 256-case
file-mode audit gained 91 matches without losses (225 matched). Independently
resolvable parameter types now retain their first missing-name findings; a
384-case audit gained 20 matches without losses (286 matched). Context names in
procedure-type signatures now use the enclosing convention's finding; a
427-case audit gained 113 matches without losses (396 matched). Nested aliases,
multiple missing names inside one type, and defaults on invalid types retain
separate gaps.
For bare invalid procedure-parameter types, simple nil, boolean, and decimal
integer defaults now retain their assignment findings. The 561-case file-mode
prototype audit gained 64 matches without losses (471 matched); named and
composite defaults retain separate recovery gaps.
Bare non-parameter default names now retain use, type-value, and assignment
findings on that path. The 296-case audit gained 69 matches without losses
(155 matched). Earlier-parameter defaults with resolved types gained 56 matches
without losses in 228 probes (152 matched); unresolved earlier parameters and
composite-type defaults remain separate gaps.
Earlier parameters whose bare types failed now retain the parameter-reference
finding: 22 matches gained without losses in 252 probes (176 matched).
Simple single-parameter procedure-type defaults now check and record through
the signature path: a 135-case audit gained 76 matches without losses (124
matched). Untyped nil defaults on nilable parameters are now recorded for
omitted calls, gaining 20 matches without losses in a 198-case audit (163
matched). Other procedure-type default forms remain outside this path.
The bounded signature path now covers multiple named parameters, one result,
and earlier-parameter defaults. A 446-case prototype audit gained 226 matches
without losses (415 matched); unnamed parameters remain outside the path.
Resolved names and builtin type-valued defaults now flow through that path;
type values report ambiguity rather than becoming parameter values. A 469-case
audit gained 70 matches without losses (455 matched). Forward default names now
defer signature checking until their declarations settle: the 359-case audit
gained 46 matches without losses (321 matched). Declaration cycles and truly
unresolved default names retain separate gaps.
Bounded operator defaults and false boolean-result suggestions now match in
more procedure signatures: a 620-case audit gained 65 matches without losses
(560 matched).
Constant division and remainder now report at the divisor span with distinct
remainder wording. The 505-case audit gained 90 matches without losses (399
matched); runtime dividends and file-constant recovery remain separate gaps.
File and local constants now retain invalid-declaration findings after a
leading zero-divisor failure, with bounded operator spelling normalization. A
195-case audit gained 69 matches without losses (177 matched). The renderer now
also handles one positional call argument: a 621-case audit gained 42 matches
without losses (567 matched). Other call and enclosing shapes remain separate.
Unary operands containing zero-divisor errors now normalize the undetermined
type finding and suppress an extra local constant follow-on. A 395-case audit
gained 68 matches without losses (366 matched).
Single-argument type conversions now retain zero-divisor recovery through the
argument; a 371-case audit gained 34 matches without losses (338 matched).
File-scope caret expressions preserve zero-divisor recovery without spurious
constant-declaration ambiguity and normalize variable diagnostics. A 313-case
file-mode audit gained 21 matches without losses (264 matched).
Bare decimal integer division or remainder by literal zero inside pointer
annotations is now checked for file declarations and non-generic procedure
parameters. The 189-case file-mode audit gained 46 matches without losses
(127 matched). Nested fields retain separate gaps.
Single untagged struct fields now report the bounded pointer-annotation
finding in file mode. A 173-case audit gained 16 matches without losses or new
partial diagnostic mismatches (66 matched). Multiple or tagged fields remain
outside this path, and file-level struct cases remain guarded in package mode.
Fixed-array bounds with unshadowed `int` or `bool` elements now report bounded
zero divisors in zero-form file declarations and direct aliases. A 210-case
file-mode audit gained 56 exact matches without losses or new partial findings
(86 matched). Other element types, procedure signatures, and local annotations
remain incomplete.
Unused diagnosed zero-form arrays now conclude in package mode after a
conservative identifier-token proof. A 471-case package audit gained 84
matches without losses or new partial findings (84 matched). References to the
invalid name remain guarded, including assignments whose compound literals
would otherwise produce an extraneous diagnostic.
Unused direct array aliases now follow the same proof. A 471-case package
prototype audit gained 20 matches without losses or new partial findings
(56 matched); the final build produced identical output for all 471 cases.
Unused declarations with empty bare composite initializers now also conclude.
A 698-case audit gained 51 matches in each mode without losses or new partial
findings (187 file-mode and 99 package-mode matches). Other initializers and
referenced declarations remain guarded.
Pure decimal `+`, `-`, and `*` array bounds now use the semantic constant
checker and cache successful counts for ordinary type construction. A
241-case prototype audit gained 50 file-mode and 102 package-mode matches
without losses or new partial findings (150 and 137 matched respectively).
Names, invalid counts, and deeper or larger literal expressions retain their
existing paths. The final candidate produced identical outputs
across the 241 audited cases in both modes; assertion-bearing package entry
proofs remain independently guarded.
Division and remainder with nonzero decimal literal divisors now use that same
semantic path. A 470-case audit gained 108 file-mode and 148 package-mode
matches without losses or new partial findings (316 and 300 matched). Zero or
nonliteral divisors retain their existing handling.
Pure computed divisors now use semantic constant comparison to prove nonzero
before evaluation. A 288-case audit gained 44 file-mode and 94 package-mode
matches without losses or new partial findings (160 and 156 matched); zero
divisors retain their prior recovery paths.
Unary plus and minus now use the same path. A 524-case audit gained 75
file-mode and 116 package-mode matches without losses or new partial findings
(271 matched in each mode). Invalid negative counts remain separate.
Negative pure counts now report and recover as zero for direct unshadowed
`int` or `bool` elements when the element spelling is unique in the file.
Evaluated array counts within array and pointer wrappers render from the
resolved type in conversion diagnostics. A 304-case guarded audit gained 75
file-mode and 70 package-mode matches without losses or new partial findings
(154 and 139 matched). Other negative element and enclosing composite shapes
remain incomplete.
Slice- and map-wrapped evaluated arrays now also render their resolved counts
in type diagnostics. A 170-case audit gained 29 matches in each mode without
losses or new partial findings (100 file-mode, 99 package-mode matched).
Zero-length array positional scalar entries now preserve bounds precedence
while retaining later-position errors; singleton default expressions render
their arithmetic spelling. A 701-case audit gained 154 matches in each mode
without losses or new partial findings (422 file-mode and 408 package-mode
matched). Calls, type-valued operands, and other unproven forms still need
separate recovery, including when a negative bound led to a zero-length array.
Unbound no-argument calls, including unshadowed builtin calls, now follow the
same bounds precedence. A 755-case audit gained 152 matches in each mode
without losses or new partial findings (455 matched in each mode). Calls with
arguments or declared callees retain their prior handling.
Direct unary-not decimal entries outside procedure defaults preserve unary
suggestion notes on the zero-array bounds finding. A 136-case audit gained
30 matches in each mode without losses or new partial findings (44 matched).
Singleton integer-array procedure defaults now use the same path; a 299-case
audit gained 26 matches in each mode without losses or new partial findings
(51 matched). Other default element types and non-singleton values retain
their existing handling.
The unary-not bounds path now covers integer and rune literals beyond decimal
digits. A 428-case audit gained 86 matches in each mode without losses or new
partial findings (110 matched). Floating-point forms remain guarded because
their suggestion notes are not yet consistently reproduced.
A prototype classified whole-valued decimals containing a trailing point as
floating constants. In a 359-case differential audit it gained no exact
matches and introduced 44 partial diagnostic changes per mode, including
unary, remainder, and zero-array cases. The prototype was not retained;
`build/trailing-dot-float-audit/` holds the reproducer. Correct handling
requires coordinated float-domain and diagnostic recovery.
An unused empty procedure with a single `#any_int` `[dynamic]int` parameter
now concludes in the proven single-file package path after publishing the
existing signature diagnostic. A 270-case audit gained four package-mode
matches without losses or new partial findings; file mode was unchanged.
Dynamic-array type construction, referenced procedures and nonempty bodies
remain incomplete.
The same bounded proof now accepts one pointer or one additional dynamic-array
layer around `int`. The 270-case audit gained four further package-mode
matches without losses or new partial findings; file mode was unchanged.
That proof now covers the other independently recognized builtin element
names. A 432-case audit gained 27 package-mode matches without losses or new
partial findings; file mode was unchanged.
The normal empty-body checker already concludes these cases, so the redundant
fallback was removed. Its removal produced identical outputs across 712 cases
in each mode.
Independent signature parts and local annotations now use the same
literal check; a 182-case file-mode audit gained 39 matches without losses
(137 matched). Recovery of unrelated errors after an invalid parameter remains
incomplete.
Divisors formed by subtracting identical decimal literals now follow the same
path. A 264-case file-mode audit gained 46 matches without losses (187 matched);
other computed divisors remain outside the check.
Direct procedure-type aliases now report the same bounded zero divisors in
file mode. A 253-case audit gained 49 matches without losses (178 matched).
The type walk now covers nested procedure-type parameters without defaults;
a 320-case file-mode audit gained 32 matches without losses or new partial
diagnostic mismatches (208 matched). Nested defaults remain outside this path;
pointer-wrapped aliases and struct fields remain guarded in package mode.
Diagnosed zero-form file declarations now conclude without a type rather than
being counted as skipped. A 116-case package audit gained 35 matches without
losses (55 matched); references requiring the invalid type and initialized
declarations remain guarded and do not yet match the reference.
Unshadowed nil-initialized variables now also conclude on that path. A
380-case package audit gained 25 matches without losses (107 matched); other
initializers and uses requiring the invalid type remain guarded.
Single-part direct procedure-type aliases now conclude after this finding. The
237-case package prototype audit gained 19 matches without losses (90 matched);
multiple-part signatures and uses requiring the invalid type remain guarded.
Multiple distinct unprefixed parameters are now accepted on this recovery path
when every parameter has a diagnosed zero divisor. A 567-case package audit
gained 21 matches without losses (65 matched); mixed signatures, defaults,
duplicate names, and uses requiring the invalid type remain guarded.
Mixed signatures now conclude when the remaining parts are directly written
resolved `int`, `bool`, or `^int` types. The 1,171-case package audit gained
90 matches with no previously matching cases lost (451 matched). Shadowed
builtins, duplicates, defaults, and other parameter types remain guarded or
retain pre-existing diagnostic mismatches. The final build matched the audited
prototype across 1,161 package cases, and no changed structured output in the
audit introduced a new mismatch.
Single-parameter aliases with an unshadowed nil default also conclude after
the finding. A 469-case package audit gained 15 matches without losses or new
structured-output mismatches (79 matched); other defaults remain guarded.
Constant-only division and remainder defaults now enter the bounded
procedure-type path; a 546-case audit gained 90 matches without losses
(396 matched). Runtime-dependent division and type-valued operator operands
remain outside that path.
Grouped unary scalar default findings now use the inner expression, gaining
14 matches without losses across 581 probes (403 matched). Unary spellings
containing trivia and grouped binary or runtime expressions still differ from
the reference rendering or diagnostic priority.

Focused tests cover signature layouts, missing/recovered children, default and
variadic rules, newline contexts, explicit body/marker roles, independent region
counts, inherited errors, whole-selection handoff, output failure atomicity,
workspace reuse/destruction, and declaration regions with full-stream/raw origins.
Stress checks include 2,000 nested result procedure types, 2,000 unnamed parameters,
2,000 nested body braces, and 1,024 generated streams in both entry modes. All
published results cross immutable syntax storage validation. Driver tests decode
escaped convention spelling and exact default digits into caller-owned buffers
that survive source/tree/workspace release; an invalid token-only body remains a
counted obligation despite clean signature grammar.

Twenty original corpus additions cover function values, named/default arguments,
variadics with following defaults, result defaults, convention equivalence, and
file-policy-controlled 'using' parameters, plus focused intended rejections.
Fourteen rejected fixtures bind the intended message to its exact byte offset and
line/column; the unterminated body checks its EOF diagnostic without a position
constraint. Local reference probes establish behavior. The
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provides primary grammar context; no upstream code or fixtures were copied.
This milestone passed 18 component checks, 125 compiler tests, 23 tooling tests,
and 137 reference cases. Evidence stays under ignored artifacts. No compiler CLI
or candidate-versus-reference compatibility measurement exists.

## Next sequence

Basic statement/body grammar and explicit region consumption are covered in
`bodies.md`; conditional statement context is covered in `conditionals.md`.
Loop headers are covered in `loops.md`.
Switch headers and case grammar are covered in `switches.md`.
Label attachment and branch provenance are covered in `labels.md`.
Polymorphic signatures and constraints are covered in `polymorphic-procedures.md`.
Record headers and unnamed fields are covered in `record-headers.md`.
Matrix/bit-set/bit-field syntax is covered in `specialized-types.md`.
Aggregate header tags are covered in `aggregate-tags.md`.
Procedure suffix tags are covered in `procedure-tags.md`.
Procedure parameter prefixes are covered in `parameter-prefixes.md`.
Shared signature names and prefix placement are covered in `shared-names.md`.
Local declaration attributes are covered in `local-attributes.md`.
Extend file attributes/directives, complex mixed fields, and file/package policy before full parse success.
Then establish owned semantic values and name/type checking, typed IR with default
first-class reachability/DCE, and explicit target/ABI input before direct encoding.
