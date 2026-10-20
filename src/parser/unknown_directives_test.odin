package parser

import "core:testing"

// Directive vocabulary inventory. `directive_known_name` composes every
// family's own matcher, so no vocabulary is duplicated and any new family
// name is covered automatically. Unknown `#` spellings are intentionally
// not reported here: unclaimed directives hand off as whole-selection
// opaque regions with prior errors preserved, while the reference reports
// "Unknown tag directive used" as a syntax error. That wording and timing
// difference is a documented compatibility decision; failure semantics
// (rejection, never success) are preserved by the closed discharge gate.
// See `docs/internal/unknown-directives.md`.

@(test)
directive_registry_lists_every_family_vocabulary :: proc(t: ^testing.T) {
	for name in ([?]string{
		"file", "directory", "line", "procedure", "location",
		"caller_location", "caller_expression", "branch_location",
		"assert", "panic", "defined", "config", "exists", "load",
		"load_hash", "load_directory", "hash",
		"bounds_check", "no_bounds_check", "type_assert", "no_type_assert",
		"partial", "reverse",
		"force_inline", "force_no_inline", "must_tail",
		"unroll",
		"type", "simd", "soa", "row_major", "column_major", "sparse",
	}) {
		testing.expect(t, directive_known_name(name), name)
	}
	for name in ([?]string{"", "unknown_directive", "inline", "cold", "unrolll"}) {
		testing.expect(t, !directive_known_name(name), name)
	}
}
