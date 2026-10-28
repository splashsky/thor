# Declaration and assignment address suggestions

Declaration/assignment checking now shares the call checker's pointer
suggestion rule. A failed typed conversion to a pointer whose element
matches the value's type adds `Suggestion: Did you mean` with the written
value prefixed by `&`. The conversion remains an error.

The driver carries hint eligibility through single-value expansion. It
uses the evaluated address hop and the existing bounded address-of walk,
without reevaluating expressions. Variables, fields, array indices,
parentheses, file declarations, and ordinary assignments qualify.
Pointer/slice hops qualify even over parameters and returned slices.
Bare parameters, ordinary call results, constants, composite literals,
string indices, unrelated pointee types, and expanded results do not.
Composite literals are intentionally excluded: explicit address-of is
legal there, but the measured reference does not suggest it.

Evidence: 16 original `declare_address_*` corpus cases compare exact
compiler streams, exit status, severity, and source positions against a
distinct candidate. The ignored command adapter only maps each corpus
package directory to its single source file, because the candidate CLI
currently takes a file. It forwards checking and version requests to the
candidate and never invokes the reference. Comparison report:
`artifacts/corpus/20261028T122626Z-aaec9cbb/report.json`.
The isolated staged tree also passes `python tools/check.py` and all
16 differential cases, independently of pre-existing workspace edits:
`artifacts/corpus/20261028T123133Z-51861e98/report.json`.
The measured reference version is `dev-2026-10-nightly:84bc3fc`, SHA-256
`19e23dbe5153cbb317e3efdac1a43951a524e775ac9054dcb937fec48b8f2d5b`.
Raw probe inputs and process streams remain under the ignored
`build/address-hints/` directory. Sixteen driver regressions pin the
same diagnostic heads, notes, and offsets. Two semantic tests pin the
explicit eligibility flag, continued rejection, retained declared type,
and diagnostic text exhaustion using bounded caller scratch.

This closes the declaration address-suggestion gap recorded in the
frontend inventory. Declaration arity/evaluation auditing, other call
and conversion diagnostics, reachability, typed IR, and the remaining
frontend checklist remain open.

The full reference corpus passes 1958/1958 cases in
`artifacts/corpus/20261028T123020Z-bf206c49/report.json`.
This is corpus coverage evidence, not proof of full frontend compatibility.
