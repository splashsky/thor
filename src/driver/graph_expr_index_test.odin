package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_string_index, m3expr_string_index_oob, and m3expr_index_nested_oob.
@(test)
retained_constant_string_indices_match_reference :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package p\na :: \"abc\"[1]\nb :: \"é\"[1]\nc :: \"abc\"[3]\nd :: \"abc\"[-1]\ne :: \"abc\"[1 / 0]\nf :: \"abc\"[3] + 1\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	scope, _ := semantic.artifact_scope(artifact, 0, .Package)
	view, view_error := source.view(bundle.snapshot)
	if !testing.expect_value(t, view_error, source.Error.None) {return}
	messages: [3]diagnostic.Message
	text: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
	}
	found := 0
	for node, i in nodes {
		spelling := view.text[int(node.span.start):int(node.span.end)]
		if node.kind == .Binary_Expression && spelling == "\"abc\"[3] + 1" {
			other_messages: [1]diagnostic.Message
			other_text: [128]u8
			other_sink := semantic.Retained_Diagnostic_Sink{messages = other_messages[:], text = other_text[:]}
			outer_input := input
			outer_input.node = syntax.Node_ID(i + 1)
			outer_input.diagnostics = &other_sink
			report: semantic.Uncovered_Report
			_, error := semantic.check_retained_expression(outer_input, &report)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			if testing.expect_value(t, other_sink.message_count, 1) {
				testing.expect_value(t, other_messages[0].message, "Index '3' is out of bounds range 0..<3, got 3")
			}
			continue
		}
		if node.kind != .Index_Expression {continue}
		parent, parent_error := syntax.node(tree, node.parent)
		if !testing.expect_value(t, parent_error, syntax.Error.None) {return}
		if parent.kind == .Binary_Expression {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		value, error := semantic.check_retained_expression(input, &report)
		switch spelling {
		case "\"abc\"[1]", "\"é\"[1]":
			if !testing.expect_value(t, error, semantic.Error.None) {return}
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
			info, info_error := semantic.type_info(artifact, value.type)
			testing.expect_value(t, info_error, semantic.Error.None)
			testing.expect_value(t, info.basic.typed, target.Basic_Kind.U8)
			buffer: [32]u8
			formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
			testing.expect_value(t, format_error, semantic.Error.None)
			testing.expect_value(t, formatted, "98" if spelling == "\"abc\"[1]" else "169")
		case "\"abc\"[3]":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Index '3' is out of bounds range 0..<3, got 3")
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, view.text[int(messages[0].primary.start):int(messages[0].primary.end)], "3")
			}
			without_sink := input
			without_sink.diagnostics = nil
			missing_report: semantic.Uncovered_Report
			_, missing_error := semantic.check_retained_expression(without_sink, &missing_report)
			testing.expect_value(t, missing_error, semantic.Error.Uncovered_Construct)
		case "\"abc\"[-1]":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			if testing.expect_value(t, sink.message_count, 2) {
				testing.expect_value(t, messages[1].message, "Index '-1' cannot be a negative value, got -1")
				testing.expect_value(t, messages[1].severity, diagnostic.Severity.Error)
				testing.expect_value(t, view.text[int(messages[1].primary.start):int(messages[1].primary.end)], "-1")
			}
		case "\"abc\"[1 / 0]":
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
			if testing.expect_value(t, sink.message_count, 3) {
				testing.expect_value(t, messages[2].message, "Division by zero not allowed")
			}
		case:
			testing.expect(t, false)
		}
		found += 1
	}
	testing.expect_value(t, found, 5)
}
