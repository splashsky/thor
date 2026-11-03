package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_constant_tag, m3decl_constant_tag_missing, m3decl_constant_tag_nonstring,
// m3decl_constant_tag_expression, m3decl_constant_tag_expression_nonstring.
@(test)
retained_constant_tag_attributes :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, valid: bool, error: semantic.Error, message: string, end: u64}{
		{"package p\n@(tag = \"value\") value :: 1\n", true, .None, "", 0},
		{"package p\n@(tag = `raw`) value :: 1\n", true, .None, "", 0},
		{"package p\n@(tag = \"\") value :: 1\n", true, .None, "", 0},
		{"package p\n@(tag = (\"on\" + \"e\")) value :: 1\n", true, .None, "", 0},
		{"package p\n@(tag) value :: 1\n", false, .None, "Expected a string value for 'tag'", 15},
		{"package p\n@(tag = 1) value :: 1\n", false, .None, "Expected a string value for 'tag'", 19},
		{"package p\n@(tag = 1 + 1) value :: 1\n", false, .None, "Expected a string value for 'tag'", 23},
		{"package p\n@(tag = undefined) value :: 1\n", false, .Uncovered_Construct, "", 0},
	}) {
		bundle := check_text("tag.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		attribute: syntax.Node_ID
		for node, i in nodes {
			if node.kind == .Attributed_Declaration {attribute = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, attribute != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		pkg, _ := semantic.artifact_scope(artifact, 0, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		messages: [1]diagnostic.Message
		text: [128]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = attribute, snapshot = bundle.snapshot,
			description = default_check_description(),
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal}, scratch = context.allocator,
			diagnostics = &sink,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_constant_attributes(input, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, valid, example.valid)
		expected_count := int(example.message != "")
		if testing.expect_value(t, sink.message_count, expected_count) && expected_count != 0 {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 12, example.end})
			without_sink := input
			without_sink.diagnostics = nil
			_, without_sink_error := semantic.retained_check_constant_attributes(without_sink, &report)
			testing.expect_value(t, without_sink_error, semantic.Error.Uncovered_Construct)
		}
		if example.valid {
			without_reader := input
			without_reader.text_reader = {}
			_, without_reader_error := semantic.retained_check_constant_attributes(without_reader, &report)
			testing.expect_value(t, without_reader_error, semantic.Error.Uncovered_Construct)
			declarations: [1]semantic.Collected_Declaration
			collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
			if !testing.expect_value(t, collect_error, semantic.Error.None) ||
			   !testing.expect_value(t, collected.count, 1) {return}
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
			files := [?]semantic.Retained_Declaration_File{{
				file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
				text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			}}
			input.description, input.declaration_files = default_check_description(), files[:]
			operand, resolve_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, resolve_error, semantic.Error.None)
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant)
			testing.expect_value(t, sink.message_count, 0)
		}
	}
}
