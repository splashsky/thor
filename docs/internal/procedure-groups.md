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
stay transparent, and anything else carries an eager entry finding while
remaining visible in order.

Entry lists own their comma/newline policy: trailing commas and a final
synthetic separator before `}` are allowed, while entries on separate lines
still require commas. `PAR135` identifies empty groups, missing entries,
missing closers, and separator violations; `PAR136` identifies non-name
entries. Duplicate entries stay visible without an eager finding, since
overload identity and previous-use checking are semantic obligations with
declaration/instantiation timing. Recovery retains every written entry and
never invents members or source bytes.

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

Overload resolution, ambiguity, membership validity, and call mapping stay
deferred to semantic checking with explicit declaration/instantiation
provenance, as do effects, traps, roots, and default reachability/DCE
decisions.

## Next sequence

Mixed shared-name/named/unnamed field forms and file-level declaration grammar
come next, then the remaining keyword/directive inventory audit and full-unit
authorization. Keep grammar, checking timing, liveness, and observability as
separate, reviewable seams.
