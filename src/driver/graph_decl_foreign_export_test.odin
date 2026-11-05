package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_foreign_export and m3decl_foreign_export_wrapped.
@(test)
retained_foreign_procedure_export_checks_values_and_duplicates :: proc(t: ^testing.T) {
	cases := [?]struct {
		text: string,
		grouped, valid, custom: bool,
		error: semantic.Error,
		messages: [2]string,
		count: int,
	}{
		{
			"package p\nforeign { @export f :: proc() --- }\n", false, false, false, .None,
			{"A foreign procedure cannot have an 'export' tag", ""}, 1,
		},
		{
			"package p\nforeign { @(export = (true)) f :: (proc() ---) }\n", false, false, false, .None,
			{"A foreign procedure cannot have an 'export' tag", ""}, 1,
		},
		{"package p\nforeign { @(export = false) f :: proc() --- }\n", false, true, false, .None, {}, 0},
		{
			"package p\nforeign { @(export = 1) f :: proc() --- }\n", false, false, false, .None,
			{"Expected either a boolean or no parameter for 'export'", "Unknown attribute element name 'export'"}, 2,
		},
		{
			"package p\nforeign { @(export = 1) f :: proc() --- }\n", false, false, true, .None,
			{"Expected either a boolean or no parameter for 'export'", ""}, 1,
		},
		{
			"package p\nforeign { @(export, export) f :: proc() --- }\n", false, false, false, .None,
			{"Previous declaration of 'export'", "A foreign procedure cannot have an 'export' tag"}, 2,
		},
		{
			"package p\nforeign { @(export = false, export) f :: proc() --- }\n", false, false, false, .None,
			{"Previous declaration of 'export'", ""}, 1,
		},
		{
			"package p\nforeign { @export a, b :: proc() ---, proc() --- }\n", true, false, false, .None,
			{"A foreign procedure cannot have an 'export' tag", "A foreign procedure cannot have an 'export' tag"}, 2,
		},
		{
			"package p\nforeign { @(linkage = \"internal\") f :: proc() --- }\n", false, false, false, .None,
			{"A foreign procedure may not have an \"internal\" linkage", ""}, 1,
		},
		{
			"package p\nforeign { @(linkage = \"internal\", linkage = \"weak\") f :: proc() --- }\n", false, false, false, .None,
			{"Previous declaration of 'linkage'", "A foreign procedure may not have an \"internal\" linkage"}, 2,
		},
		{
			"package p\nforeign { @(linkage = \"internal\") a, b :: proc() ---, proc() --- }\n", true, false, false, .None,
			{"A foreign procedure may not have an \"internal\" linkage", "A foreign procedure may not have an \"internal\" linkage"}, 2,
		},
		{
			"package p\nforeign { @(linkage = \"bogus\") f :: proc() --- }\n", false, false, false, .None,
			{"Invalid linkage 'bogus'. Valid kinds:", ""}, 1,
		},
		{"package p\nforeign { @(linkage = \"weak\") f :: proc() --- }\n", false, false, false, .Uncovered_Construct, {}, 0},
		{
			"package p\nforeign { @disabled f :: proc() --- }\n", false, false, false, .None,
			{"Expected a boolean value for 'disabled'", ""}, 1,
		},
		{
			"package p\nforeign { @(disabled = (1)) f :: proc() --- }\n", false, false, false, .None,
			{"Expected a boolean value for 'disabled'", ""}, 1,
		},
		{"package p\nforeign { @(disabled = false) f :: proc() --- }\n", false, true, false, .None, {}, 0},
		{
			"package p\nforeign { @(disabled = false) f :: proc() -> int --- }\n", false, false, false, .None,
			{"Procedure with the 'disabled' attribute may not have any return values", ""}, 1,
		},
		{"package p\nforeign { @(disabled = true) f :: proc() --- }\n", false, false, false, .Uncovered_Construct, {}, 0},
		{
			"package p\nforeign { @(disabled, disabled) f :: proc() --- }\n", false, false, false, .None,
			{"Expected a boolean value for 'disabled'", "Previous declaration of 'disabled'"}, 2,
		},
	}
	for example in cases {
		bundle := check_text("foreign_export.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                    inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && !bundle.has_errors) {return}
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
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [2]semantic.Collected_Declaration
		blocks: [1]semantic.Retained_Pending_Foreign_Block
		members: [2]semantic.Retained_Pending_Foreign_Member
		pending := semantic.Retained_Pending_Foreign{blocks = blocks[:], members = members[:]}
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collect_error := semantic.collect_retained_pending_file_foreign_declarations(
			artifact, pkg, file, bundle.snapshot, tree, declarations[:], &pending, reader,
		)
		expected_members := 2 if example.grouped else 1
		if !testing.expect(t, collect_error == .None && collected.count == expected_members && collected.uncovered == 0) {return}
		for declaration in declarations[:collected.count] {
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [3]diagnostic.Message
		notes: [8]string
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		custom := [?]string{"export"}
		options := semantic.Check_Options{}
		if example.custom {
			options.custom_attributes = custom[:]
			options.custom_attributes_present = true
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = blocks[0].block.id, snapshot = bundle.snapshot,
			declaration_files = files[:], text_reader = reader, diagnostics = &sink, options = options,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			description = default_check_description(), scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		valid, error := semantic.retained_check_foreign_block(input, &pending, &report)
		testing.expect_value(t, error, example.error)
		testing.expect_value(t, valid, example.valid)
		if testing.expect_value(t, sink.message_count, example.count) {
			for index in 0..<example.count {
				testing.expect_value(t, messages[index].message, example.messages[index])
				if messages[index].message == "A foreign procedure cannot have an 'export' tag" {
					span := messages[index].primary
					testing.expect(t, span.file == 1 && example.text[int(span.start):int(span.end)] == "proc()")
				}
				if messages[index].message == "A foreign procedure may not have an \"internal\" linkage" {
					span := messages[index].primary
					name := "f"
					if example.grouped {name = "a" if index == 0 else "b"}
					testing.expect(t, span.file == 1 && example.text[int(span.start):int(span.end)] == name)
				}
			}
		}
	}
}
