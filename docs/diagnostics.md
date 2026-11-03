# Diagnostics contract

A diagnostic is data: stable code, severity, primary source span, message,
secondary labels, optional notes, and optional correction guidance. Spans are
half-open UTF-8 byte ranges in a source snapshot. The renderer computes display
lines and columns without changing those ranges.

Write messages in ordinary language. Name the offending construct, explain the
constraint, and suggest a concrete correction if it is known. Never guess at a
fix or leak internal IR, allocator, or backend terminology into a source error.
Keep technical context as optional structured detail when it helps the reader.
Errors prevent success; warnings identify actionable concerns; informational
messages explain requested actions. Severity and stable codes are not styling.

Rendering is separate from detection. Text, structured output, terminal color,
and verbosity are driver choices. Normal output goes to its documented stream;
diagnostics go to stderr. Color requires explicit terminal policy. Rendering may
not depend on hash iteration order, thread scheduling, locale, or wall time.

Sort diagnostics by the selected reference's observable order for their phase;
package parse diagnostics follow its sequential position order across files and
packages. See `docs/compatibility.md` for scheduling-dependent reference output.
The parse error budget is applied before sorting and same-position merging:
tokenizer, literal, parser, and injected file-policy findings are counted in
emission order across sequentially parsed files. Warnings do not consume the
limit, and the first additional error stops further publication. Rendered JSON
counts retained records after merging, including warnings.
Retain relevant secondary locations. An internal failure is
reported separately from a source error and returns a failing process status.
Do not catch internal failures and label the source invalid.

Human-first wording and strict compatibility must be evaluated together. Record
an intentional presentation divergence in the compatibility contract and test
its semantic meaning. Until such a policy is explicitly adopted, the corpus
compares normalized compiler streams exactly. Do not erase wording, severity,
locations, warnings, or ordering merely to obtain a passing comparison.

Identity and version strings are injected metadata. No diagnostic includes
implementation progress. Tracing is opt-in and separate from normal streams.

Reachability and dead-code elimination are default, first-class compiler
capabilities. They must preserve reference-required errors, warnings, source
locations, and compile-time evaluation behavior. Root/dependency explanations
are opt-in observations, separate from required user diagnostics.
