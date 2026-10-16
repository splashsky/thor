# Declaration collection and name lookup

`lookup_name` and `validate_names` in `src/semantic/lookup.odin` resolve
and check names over one artifact. Every rule below comes from reference
probes against `dev-2026-10-nightly:84bc3fc`; the reference message is
quoted for each failure.

## Reference rule table

| Case | Reference result |
|---|---|
| Same name twice in one scope | `Redeclaration of 'x' in this scope`, previous location attached |
| Inner scope reuses an outer name | Accepted (shadowing) |
| `_` declared twice | Accepted (blank never collides, never resolves) |
| Local declaration collides with a `using`-provided name | `Redeclaration of 'v' in this scope`, previous is the provided declaration |
| Two `using` imports provide one name | `Namespace collision while 'using' import name 'inner2' of: v`, both providers attached |
| `@(private)` reached through `using` | `Undeclared name: hidden` (invisible, not "not exported") |
| `@(private)` reached through a selector | `'hidden' is not exported by 'mypkg'` (selector-level, milestone 4) |
| `using` at file scope | Rejected by grammar (`Only declarations are allowed at file scope`) |
| `using` in a procedure body | Rejected without `#+feature using-stmt` |

Two findings fell out of the probes beyond the checklist. First, the
feature gate: procedure-level `using` needs a per-file `#+feature
using-stmt` tag, which is the first observed `#+feature` surface and an
input to future feature-policy work. Second, collisions are never silent
shadowing, which is why lookup resolves only valid programs while a
separate validation pass reports.

## Model

Lookup walks the scope chain inside out: direct members first, then
`using` edges in edge order, then the parent scope. Tables scan whole, so
forward references work and declaration order never matters. Edges
contribute their target's direct members one level deep; edges that name
an import symbol see only public members. Using targets must be declared
earlier than the scope naming them, so using cycles are impossible by
construction; identical edges repeat idempotently. Value dependency cycles
need evaluation and belong to checking.

Validation reports `SEM001` (direct duplicates, previous declaration as
label), `SEM002` (direct against `using`, provided declaration as label),
and `SEM003` (using against using, both providers as labels, error at the
later `using` site naming that import). Import aliases never collide here;
assembly already owns `PKG002`/`PKG003`. Message text composes into caller
buffers and exhausted buffers stop the pass with `Exhausted` instead of
dropping findings.

## Open gaps

Transitive `using` (through a target's own edges) is one level only,
unprobed. Cross-artifact `using` (naming another package's scope) resolves
at multi-package collection time; the visibility rule it needs is already
implemented. Duplicate identical `using` edges are idempotent by decision,
not by probe.
