package parser

import "../diagnostic"
import "../lexer"
import "../source"
import "../syntax"
import "core:testing"

@(private="package")
Outline_Fixture :: struct {
	snapshot: source.Snapshot,
	tokens: [256]Input_Token,
	nodes: [512]syntax.Node,
	messages: [64]diagnostic.Message,
	notes: [64]string,
	text: [8192]u8,
	input: Input_Result,
	result: File_Result,
}

@(private="package", require_results)
make_outline :: proc(t: ^testing.T, text: string, fixture: ^Outline_Fixture, upstream_has_errors := false) -> bool {
	_ = upstream_has_errors
	snapshot, creation_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, creation_error, source.Error.None) {return false}
	fixture.snapshot = snapshot
	raw: [1024]lexer.Token
	messages: [1024]diagnostic.Message
	lexical, lexical_error := lexer.scan(snapshot, raw[:], messages[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {return false}
	input, input_error := normalize_input(snapshot, raw[:lexical.token_count], fixture.tokens[:], messages[:])
	if !testing.expect_value(t, input_error, Input_Error.None) {return false}
	fixture.input = input
	result, error := parse_file(snapshot, raw[:lexical.token_count], fixture.tokens[:input.token_count], fixture.nodes[:], fixture.messages[:], fixture.notes[:], fixture.text[:], descent_test_decode, context.allocator)
	if !testing.expect_value(t, error, Expression_Error.None) {return false}
	fixture.result = result
	return true
}

@(test)
directive_registry_lists_every_family_vocabulary :: proc(t: ^testing.T) {
	for name in ([?]string{
		"file", "directory", "line", "procedure", "location",
		"caller_location", "caller_expression", "branch_location",
		"assert", "panic", "defined", "config", "exists", "load",
		"load_hash", "load_directory", "hash",
		"bounds_check", "no_bounds_check", "type_assert", "no_type_assert",
		"partial", "reverse", "force_inline", "force_no_inline", "must_tail",
		"unroll", "type", "simd", "soa", "row_major", "column_major", "sparse",
	}) {
		testing.expect(t, directive_known_name(name), name)
	}
	for name in ([?]string{"", "unknown_directive", "inline", "cold", "unrolll"}) {
		testing.expect(t, !directive_known_name(name), name)
	}
}
