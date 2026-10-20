package parser

import "../source"
import "../syntax"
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

@(test)
inventory_handoff_corners_keep_silent_opaque_regions :: proc(t: ^testing.T) {
	// `#` followed by a non-identifier hands off whole at file scope:
	// the reference reports `Unknown tag directive used` plus an
	// expected-identifier finding, while the outline keeps one silent
	// region for the closed discharge gate.
	for text in ([?]string{"package main; # 1", "package main; # \"x\""}) {
		fixture: Outline_Fixture
		if make_outline(t, text, &fixture) {
			testing.expect(t, !fixture.result.has_errors)
			testing.expect_value(t, fixture.result.diagnostic_count, 0)
			testing.expect_value(t, count_kind(&fixture, .Region), 1)
		}
		source.destroy_snapshot(&fixture.snapshot)
	}
	// A directive inside a foreign body keeps the whole foreign region.
	{
		fixture: Outline_Fixture
		defer source.destroy_snapshot(&fixture.snapshot)
		if !make_outline(t, "package main; foreign foo { #unknown bar :: proc() {} }", &fixture) {
			return
		}
		testing.expect(t, !fixture.result.has_errors)
		testing.expect_value(t, fixture.result.diagnostic_count, 0)
		testing.expect_value(t, count_kind(&fixture, .Region), 1)
	}
	// Statement and type positions hand off with no new findings.
	{
		f: Expression_Fixture
		defer destroy_expression_fixture(&f)
		if !make_expression(t, "{# 1}", &f, body_context = true) {
			return
		}
		testing.expect(t, !f.result.has_errors)
		testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
		testing.expect_value(t, f.result.region_count, 1)
		testing.expect_value(t, f.result.diagnostic_count, 0)
	}
	{
		f: Expression_Fixture
		defer destroy_expression_fixture(&f)
		if !make_expression(t, "#unknown i32", &f, type_context = true) {
			return
		}
		testing.expect_value(t, f.result.expression, syntax.Node_ID(0))
		testing.expect_value(t, f.result.region_count, 1)
		testing.expect_value(t, f.result.diagnostic_count, 0)
	}
}
