package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_member_resolves_its_library :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text, library, message: string,
		valid, file_library: bool,
		error: semantic.Error,
	}{
		{"package p\nforeign import lib \"system:c\"\nforeign lib { x: int }\n", "lib", "", true, true, .None},
		{"package p\n@(export) foreign import lib \"system:c\"\nforeign lib { x: int }\n", "lib", "", true, false, .None},
		{"package p\nforeign _ { x: int }\n", "", "", true, false, .None},
		{"package p\nforeign { x: int }\n", "", "", true, false, .None},
		{"package p\nlibrary: int\nforeign library { x: int }\n", "", "'library' cannot be used as a library name", false, false, .None},
		{"package p\nforeign missing { x: int }\n", "", "Undeclared name: missing", false, false, .None},
		{"package p\nlibrary :: 1\nforeign library { x: int }\n", "", "", false, false, .Uncovered_Construct},
	}) {
		bundle := check_text("foreign.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [4]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) {return}
		member: semantic.Collected_Declaration
		for declaration in declarations[:collected.count] {
			node, node_error := syntax.node(tree, declaration.declaration)
			if node_error != .None {testing.fail(t); return}
			if node.kind == .Foreign_Value_Declaration {member = declaration}
		}
		if !testing.expect(t, member.symbol != 0) {return}
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, member), semantic.Error.None) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = member.declaration,
			snapshot = bundle.snapshot, declaration_files = files[:], diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		result, error := semantic.retained_check_foreign_member_library(input, member.symbol, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, result.valid, example.valid)
		if example.library != "" {
			library, lookup_error := semantic.lookup_name(artifact, file, example.library)
			testing.expect(t, lookup_error == .None && result.library == library)
		} else {
			testing.expect_value(t, result.library, semantic.Symbol_ID(0))
		}
		if example.message != "" {
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				span := messages[0].primary
				testing.expect(t, span.file == 1 && span.end > span.start &&
					example.text[int(span.start):int(span.end)] == ("missing" if example.message == "Undeclared name: missing" else "library"))
			}
		} else {
			testing.expect_value(t, sink.message_count, 0)
		}
		if example.library != "" {
			input.unverified_package_scope = true
			unverified, unverified_error := semantic.retained_check_foreign_member_library(input, member.symbol, &report)
			if example.file_library {
				testing.expect_value(t, unverified_error, semantic.Error.None)
				testing.expect(t, unverified.valid && unverified.library == result.library)
			} else {
				testing.expect_value(t, unverified_error, semantic.Error.Uncovered_Construct)
			}
		} else if example.message != "" {
			sink.message_count = 0
			input.unverified_package_scope = true
			_, unverified_error := semantic.retained_check_foreign_member_library(input, member.symbol, &report)
			testing.expect_value(t, unverified_error, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		}
	}

	// Reference: m3decl_foreign_member_library.
	@(test)
	retained_program_advances_past_file_scoped_foreign_library :: proc(t: ^testing.T) {
		text := "package p\nforeign import lib \"system:c\"\nforeign lib { x: int }\n"
		bundle := check_text("foreign.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                    inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		import_node := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Foreign_Import_Declaration {import_node = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, import_node != 0) {return}
		paths := [?]semantic.Retained_Foreign_Import_Path{{file = 1, declaration = import_node, path = "c"}}
		files := [?]semantic.Retained_Program_File{{
			package_index = 0, snapshot = bundle.snapshot, tree = tree, declaration_capacity = len(nodes),
			statement_capacity = len(nodes), number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			text_reader = {user_data = &bundle, decode = graph_decode_text_literal},
		}}
		result, error := semantic.retained_check_program({
			package_count = 1, files = files[:], description = default_check_description(),
			options = {no_entry_point = true}, foreign_import_paths = paths[:], scratch = context.allocator,
		})
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		testing.expect_value(t, result.stage, semantic.Retained_Program_Stage.Resolution)
		testing.expectf(t, result.first.start > 0 && result.first.end <= u64(len(text)) &&
		                   text[int(result.first.start):int(result.first.end)] == "int",
		                   "stopped at %v %v", result.first_kind, result.first)
	}

	@(test)
	retained_foreign_procedure_body_checks_each_member :: proc(t: ^testing.T) {
		text := "package p\nforeign { a, b :: proc() {}, (proc() {}); c :: proc() --- }\n"
		bundle := check_text("foreign.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [3]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect(t, collect_error == .None && collected.count == 3) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		diagnostic_text: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = diagnostic_text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			declaration_files = files[:], diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		for declaration, index in declarations {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
			input.node = declaration.declaration
			valid, error := semantic.retained_check_foreign_procedure_body(input, declaration.symbol, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, valid, index == 2)
		}
		if !testing.expect_value(t, sink.message_count, 2) {return}
		for message in messages {
			testing.expect_value(t, message.message, "A foreign procedure cannot have a body")
			span := message.primary
			testing.expect(t, span.file == 1 && text[int(span.start):int(span.end)] == "{}")
		}
		testing.expect(t, messages[0].primary.start < messages[1].primary.start)
	}

	@(test)
	retained_foreign_variable_checks_each_initializer :: proc(t: ^testing.T) {
		text := "package p\nforeign { left, right: int = 1, 2; plain: int; inferred := 3 }\n"
		bundle := check_text("foreign.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [4]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect(t, collect_error == .None && collected.count == 4) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [3]diagnostic.Message
		diagnostic_text: [256]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = diagnostic_text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			declaration_files = files[:], diagnostics = &sink,
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		for declaration, index in declarations {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
			input.node = declaration.declaration
			valid, error := semantic.retained_check_foreign_variable_initializer(input, declaration.symbol, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, valid, index == 2)
			if index == 0 {
				without_sink := input
				without_sink.diagnostics = nil
				_, no_sink_error := semantic.retained_check_foreign_variable_initializer(without_sink, declaration.symbol, &report)
				testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
			}
		}
		if !testing.expect_value(t, sink.message_count, 3) {return}
		for message, index in messages {
			testing.expect_value(t, message.message, "A foreign variable declaration cannot have a default value")
			span := message.primary
			member := declarations[index if index < 2 else 3]
			member_span, span_error := semantic.symbol_span(artifact, member.symbol)
			testing.expect(t, span_error == .None && span.file == 1 && span.start == member_span.start && span.end == span.start)
		}
	}
}
