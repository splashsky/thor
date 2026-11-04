package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3decl_foreign_import_constants and m3decl_foreign_import_attributes_invalid.
@(test)
retained_foreign_import_attributes :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		ok: bool,
		error: semantic.Error,
		priority: i64,
		flags: string,
		messages: [2]string,
	}{
		{"package p\n@(priority_index = (2 + 3), extra_linker_flags = \" -z \", require, ignore_duplicates, export)\nforeign import lib \"system:a\"\n",
		 true, .None, 5, "\"-z\"", {}},
		{"package p\n@(priority_index = false, extra_linker_flags = 3)\nforeign import lib \"system:a\"\n",
		 false, .None, 0, "", {"Expected an integer value for 'priority_index'", "Expected a string value for 'extra_linker_flags'"}},
		{"package p\n@(force, require = true)\nforeign import lib \"system:a\"\n",
		 false, .None, 0, "", {"'force' was replaced with 'require'", "Expected no parameter for 'require'"}},
		{"package p\n@(require, require)\nforeign import lib \"system:a\"\n",
		 false, .None, 0, "", {"Previous declaration of 'require'", ""}},
		{"package p\n@(priority_index = false, unknown)\nforeign import lib \"system:a\"\n",
		 false, .Uncovered_Construct, 0, "", {}},
	}) {
		bundle := check_text("foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		declaration := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Foreign_Import_Declaration {declaration = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, declaration != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}, {}), semantic.Error.None) {return}
		messages: [2]diagnostic.Message
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declaration, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		attributes, valid, error := semantic.retained_check_foreign_import_attributes(input, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, valid, example.ok)
		count := 0
		for message in example.messages {if message != "" {count += 1}}
		if testing.expect_value(t, sink.message_count, count) {
			for i in 0..<count {
				testing.expect_value(t, messages[i].message, example.messages[i])
				testing.expect_value(t, messages[i].severity, diagnostic.Severity.Error)
				if example.messages[0] == "Expected an integer value for 'priority_index'" {
					testing.expect_value(t, messages[i].primary, source.Span{1, u64(12 if i == 0 else 36), u64(34 if i == 0 else 58)})
				}
			}
		}
		if example.ok {
			testing.expect(t, attributes.exported && attributes.required && attributes.ignore_duplicates)
			testing.expect_value(t, attributes.priority_index, example.priority)
			formatted: [64]u8
			flags, flags_error := semantic.retained_exact_format(checker, attributes.extra_linker_flags, 64, formatted[:], context.allocator)
			testing.expect_value(t, flags_error, semantic.Error.None)
			testing.expect_value(t, flags, example.flags)
		}
	}
}
