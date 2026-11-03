# Mixed declaration forms and constrained attribute groups

Reachability and dead-code elimination are default, first-class compiler
capabilities in every normal build mode. Preserve written names, defaults,
group membership, source order, required diagnostics, and checking provenance.
Spelling alone authorizes no aliasing, policy, retention, or removal.

## Mixed shared-name, named, unnamed, and default-value forms

Parameter, result, record-parameter, and structure-field lists keep the
names-first reading the reference probes establish: a top-level ':' introduces
one declaration whose leading identifiers are all binding names, while ':' plus
'=' spells an inferred `:=` declaration. No implementation change was needed;
the existing greedy name lists, `PAR038`/`PAR080` lone-name findings, `PAR039`
shared-default findings, `PAR042` unnamed-default findings, and `PAR034` field
default findings already match reference accept/reject behavior on every
probed mixture, including builtin-identifier first names, trailing inferred
defaults, shared inferred defaults, polymorphic defaults, and field `:=`
forms. Three parser tests now lock shared names, inferred defaults, lone
names, shared defaults, and field defaults across parameters, results, and
fields. Five corpus additions record shared-name calls, inferred defaults, an
inferred-result runtime case, and lone-name rejections with exact positions.

Name-versus-type identity, default constness, `using` policy, and
declaration/instantiation checking timing stay deferred to semantic analysis
with explicit provenance.

## Constrained attribute groups

The whole-file parser retains attribute groups and their entries in the file
tree. Entry values use expression grammar, including nested delimiters and
constraint commas. Corpus cases cover constrained groups and bare-'where'
rejection.

Entry applicability, value validity, duplicate processing order, and generic
declaration/instantiation timing stay deferred to semantic analysis.

## Evidence

Reference probes establish every boundary: names-first grouping, shared and
inferred defaults, lone-name rejections, field-default timing, bare and empty
groups, where-constrained proc values with constraint commas, and bare-'where'
rejection. Local system-compiler probes and the
[official parser](https://github.com/odin-lang/Odin/blob/master/src/parser.cpp)
provide grammar evidence. No upstream implementation or fixtures were copied.
Reference identity is `dev-2026-10-nightly:84bc3fc` (binary SHA-256
`140E3801…5753BE49`). Verification passes 18 component checks, 378 compiler
tests, 25 tooling tests, and 869 reference cases. Evidence stays under ignored
artifacts. Candidate compatibility remains unmeasured; no compiler CLI or
emitter is supplied here.

## Next sequence

File-level declaration grammar comes next, including conditional declarations
and composition of imports, attributes, foreign regions, and directives. Keep
grammar, checking timing, liveness, and observability as separate, reviewable
seams.
