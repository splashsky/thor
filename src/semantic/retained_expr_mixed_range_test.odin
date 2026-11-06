package semantic

import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_mixed_range_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	text := (^string)(user_data)^
	if token.kind != .Integer || token.span.end > u64(len(text)) || token.span.end < token.span.start ||
	   token.span.end - token.span.start > u64(len(output)) {return {}, false, .Invalid_Value}
	count := int(token.span.end - token.span.start)
	for i in 0..<count {
		digit := text[int(token.span.start) + i]
		if digit < '0' || digit > '9' {return {}, false, .Invalid_Value}
		output[i] = digit - '0'
	}
	return literal.Number{kind = .Integer, base = 10, digits = output[:count]}, true, .None
}

@(private="package")
retained_mixed_range_rune :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Text_Result, bool, Error) {
	if token.kind != .Rune || len(output) < 1 {return {}, false, .Invalid_Value}
	output[0] = 'a'
	return {byte_count = 1, rune_value = 'a'}, true, .None
}

// Reference: m3fmt_mixed_range_key and its wrapped form.
@(test)
retained_range_promotes_mixed_untyped_numeric_bounds :: proc(t: ^testing.T) {
	for reverse in ([2]bool{false, true}) {
		text := "'a'..=100" if reverse else "0..<'a'"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Integer, span = {1, 0, 1}}, {kind = .Range_Half, span = {1, 1, 4}},
			{kind = .Rune, span = {1, 4, 7}}, {kind = .EOF, span = {1, 7, 7}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 7}, tokens = {0, 4}},
			{kind = .Range_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 3}},
			{kind = .Literal_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 4}, tokens = {1, 2}},
			{kind = .Literal_Expression, parent = 2, span = {1, 4, 7}, tokens = {2, 3}},
		}
		if reverse {
			tokens[0] = {kind = .Rune, span = {1, 0, 3}}
			tokens[1] = {kind = .Range_Full, span = {1, 3, 6}}
			tokens[2] = {kind = .Integer, span = {1, 6, 9}}
			tokens[3] = {kind = .EOF, span = {1, 9, 9}}
			nodes[0].span.end, nodes[1].span.end = 9, 9
			nodes[2].span.end = 3
			nodes[3].span = {1, 3, 6}
			nodes[4].span = {1, 6, 9}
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
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
			number_reader = {user_data = &text, decode = retained_mixed_range_number},
			text_reader = {decode = retained_mixed_range_rune},
		}
		report: Uncovered_Report
		interval, error := retained_check_range(input, &report, false, false)
		if !testing.expect_value(t, error, Error.None) {continue}
		data := (^Retained_Checker_Data)(checker)
		lower, _ := retained_basic_info(artifact, interval.lower.type)
		upper, _ := retained_basic_info(artifact, interval.upper.type)
		testing.expect_value(t, lower.typed, target.Basic_Kind.Rune)
		testing.expect_value(t, upper.typed, target.Basic_Kind.Rune)
		testing.expect_value(t, data.values[int(interval.lower.exact) - 1].value.components[0].text, "97" if reverse else "0")
		testing.expect_value(t, data.values[int(interval.upper.exact) - 1].value.components[0].text, "100" if reverse else "97")
	}
}
