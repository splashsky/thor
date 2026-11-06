package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:mem"
import "core:testing"

@(private="package")
Retained_Literal_Scratch_Reader :: struct {
	minimum, calls: int,
}

@(private="package")
retained_literal_scratch_read :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	reader := (^Retained_Literal_Scratch_Reader)(user_data)
	reader.calls += 1
	if token.kind != .Integer {return {}, false, .Invalid_Value}
	if len(output) < reader.minimum {return {}, false, .Too_Small}
	output[0] = 1
	return {kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

@(private="package")
retained_literal_scratch_read_text :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	reader := (^Retained_Literal_Scratch_Reader)(user_data)
	reader.calls += 1
	if token.kind != .String {return {}, false, .Invalid_Value}
	if len(output) < reader.minimum {return {}, false, .Too_Small}
	output[0] = 'a'
	return {byte_count = 1}, true, .None
}

@(test)
retained_literal_scratch_scales_with_token_and_retries_reader :: proc(t: ^testing.T) {
	text_bytes := make([]u8, 100000, context.allocator)
	defer delete(text_bytes)
	for &byte in text_bytes {byte = ' '}
	text_bytes[0] = '1'
	snapshot, source_error := source.create_snapshot(1, "input", string(text_bytes), context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Integer, span = {1, 0, 1}}, {kind = .EOF, span = {1, 100000, 100000}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 100000}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	for minimum in ([?]int{1, 32}) {
		tracker: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracker, context.allocator)
		reader := Retained_Literal_Scratch_Reader{minimum = minimum}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = mem.tracking_allocator(&tracker),
			number_reader = {user_data = &reader, decode = retained_literal_scratch_read},
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expectf(t, tracker.peak_memory_allocated < 4096,
		                "literal scratch peak %d", tracker.peak_memory_allocated)
		if minimum > 1 {testing.expect(t, reader.calls > 1)}
		mem.tracking_allocator_destroy(&tracker)
	}
	text_bytes[0], text_bytes[1], text_bytes[2] = '"', 'a', '"'
	text_snapshot, text_source_error := source.create_snapshot(2, "text", string(text_bytes), context.allocator)
	if !testing.expect_value(t, text_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&text_snapshot)
	text_tokens := [?]syntax.Token{
		{kind = .String, span = {2, 0, 3}}, {kind = .EOF, span = {2, 100000, 100000}},
	}
	text_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 100000}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 1, span = {2, 0, 3}, tokens = {0, 1}},
	}
	text_tree, text_tree_error := syntax.create_tree(text_snapshot, text_tokens[:], text_nodes[:], context.allocator)
	if !testing.expect_value(t, text_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&text_tree)
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	reader := Retained_Literal_Scratch_Reader{minimum = 32}
	input := Retained_Check_Input{
		checker = checker, tree = text_tree, scope = scope, node = 2, snapshot = text_snapshot,
		description = target.windows_amd64(), scratch = mem.tracking_allocator(&tracker),
		text_reader = {user_data = &reader, decode = retained_literal_scratch_read_text},
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	testing.expect(t, reader.calls > 1)
	testing.expectf(t, tracker.peak_memory_allocated < 4096,
	                "text literal scratch peak %d", tracker.peak_memory_allocated)
	if value.exact != 0 {
		testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value.string_value, "a")
	}
	mem.tracking_allocator_destroy(&tracker)
	short_snapshot, short_source_error := source.create_snapshot(3, "short", "1", context.allocator)
	if !testing.expect_value(t, short_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&short_snapshot)
	short_tokens := [?]syntax.Token{
		{kind = .Integer, span = {3, 0, 1}}, {kind = .EOF, span = {3, 1, 1}},
	}
	short_nodes := [?]syntax.Node{
		{kind = .File, span = {3, 0, 1}, tokens = {0, 2}},
		{kind = .Literal_Expression, parent = 1, span = {3, 0, 1}, tokens = {0, 1}},
	}
	short_tree, short_tree_error := syntax.create_tree(short_snapshot, short_tokens[:], short_nodes[:], context.allocator)
	if !testing.expect_value(t, short_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&short_tree)
	short_reader := Retained_Literal_Scratch_Reader{minimum = 32}
	short_input := Retained_Check_Input{
		checker = checker, tree = short_tree, scope = scope, node = 2, snapshot = short_snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		number_reader = {user_data = &short_reader, decode = retained_literal_scratch_read},
	}
	_, short_error := check_retained_expression(short_input, &report)
	testing.expect_value(t, short_error, Error.Too_Small)
}
