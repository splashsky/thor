package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_foreign_import_value_types and foreign_import_expr.
@(test)
retained_foreign_import_expression_values :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, valid: bool, error: semantic.Error, messages: [3]string}{
		{"package p\nforeign import lib {17, false, 1.5}\n", false, .None, {
			"Expected a constant string value, got value of type 'untyped integer'",
			"Expected a constant string value, got value of type 'untyped bool'",
			"Expected a constant string value, got value of type 'untyped float'",
		}},
		{"package p\nforeign import lib {\"system:\" + \"example\"}\n", true, .None, {}},
		{"package p\nforeign import lib {string16(\"system:example\")}\n", false, .Uncovered_Construct, {}},
		{"package p\nforeign import lib {cstring(\"system:example\")}\n", false, .Uncovered_Construct, {}},
		{"package p\nforeign import lib {17, missing}\n", false, .Uncovered_Construct, {}},
		{"package p\nforeign import lib {path}\n", false, .None, {
			"Expected a constant string value, got 'path'", "", "",
		}},
		{"package p\nforeign import lib {(path)}\n", false, .None, {
			"Expected a constant string value, got '(path)'", "", "",
		}},
		{"package p\nforeign import lib \"system:example\"\n", true, .None, {}},
		{"package p\nforeign import lib `system:example`\n", true, .None, {}},
	}) {
		bundle := check_text("foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		declaration: syntax.Node_ID
		for node, i in nodes {
			if node.kind == .Foreign_Import_Declaration {declaration = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, declaration != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		package_scope, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, package_scope, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}, {}), semantic.Error.None) {return}
		string_symbol, string_error := semantic.lookup_name(artifact, universe, "string")
		string_type, type_error := semantic.symbol_type(artifact, string_symbol)
		path, path_error := semantic.artifact_symbol(artifact, "path", package_scope, .Variable, string_type, false, {})
		if !testing.expect(t, string_error == .None && type_error == .None && path_error == .None) {return}
		if !testing.expect_value(t, semantic.retained_register_resolved_entity(checker, path, .Variable), semantic.Error.None) {return}
		messages: [3]diagnostic.Message
		text: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declaration, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal}, scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_import_values(input, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, valid, example.valid)
		count := 0
		for message in example.messages {if message != "" {count += 1}}
		if testing.expect_value(t, sink.message_count, count) {
			for i in 0..<count {
				testing.expect_value(t, messages[i].message, example.messages[i])
				testing.expect_value(t, messages[i].severity, diagnostic.Severity.Error)
			}
			if count == 3 {
				testing.expect_value(t, messages[0].primary, source.Span{1, 30, 32})
				testing.expect_value(t, messages[1].primary, source.Span{1, 34, 39})
				testing.expect_value(t, messages[2].primary, source.Span{1, 41, 44})
				without_sink := input
				without_sink.diagnostics = nil
				_, no_sink_error := semantic.retained_check_foreign_import_values(without_sink, &report)
				testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
				short_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:2], text = text[:]}
				short_input := input
				short_input.diagnostics = &short_sink
				_, short_error := semantic.retained_check_foreign_import_values(short_input, &report)
				testing.expect_value(t, short_error, semantic.Error.Exhausted)
				testing.expect_value(t, short_sink.message_count, 0)
				testing.expect_value(t, short_sink.text_count, 0)
			}
		}
	}
}
