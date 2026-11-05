package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_variable_attributes_distinguish_unknown_and_known :: proc(t: ^testing.T) {
	cases := [?]struct {
		text: string,
		custom: bool,
		error: semantic.Error,
		valid: bool,
		messages: [2]string,
		count: int,
		grouped: bool,
	}{
		{
			"package p\nforeign { @(mystery, mystery) a: int }\n", false, .None, false,
			{"Unknown attribute element name 'mystery'", "Previous declaration of 'mystery'"}, 2, false,
		},
		{
			"package p\nforeign { @(mystery, mystery) a: int }\n", true, .None, false,
			{"Previous declaration of 'mystery'", ""}, 1, false,
		},
		{"package p\nforeign { @(mystery = (missing)) a: int }\n", true, .None, true, {}, 0, false},
		{"package p\nforeign { @(linkage = \"internal\") a: int }\n", false, .Uncovered_Construct, false, {}, 0, false},
		{
			"package p\nforeign { @(linkage = \"bogus\") a: int }\n", false, .None, false,
			{"Invalid linkage 'bogus'. Valid kinds:", ""}, 1, false,
		},
		{
			"package p\nforeign { @(linkage = 1) a: int }\n", false, .None, false,
			{"Expected either a string 'linkage'", "Unknown attribute element name 'linkage'"}, 2, false,
		},
		{
			"package p\nforeign { @(linkage = 1) a: int }\n", true, .None, false,
			{"Expected either a string 'linkage'", ""}, 1, false,
		},
		{
			"package p\nforeign { @(linkage = \"bad\\x00tail\") a: int }\n", false, .None, false,
			{"Invalid linkage 'bad'. Valid kinds:", ""}, 1, false,
		},
		{
			"package p\nforeign { @static a: int }\n", false, .None, false,
			{"@(static) is not supported for global variables, nor required", ""}, 1, false,
		},
		{
			"package p\nforeign { @(static = 1) a: int }\n", false, .None, false,
			{"'static' does not have any parameters", "@(static) is not supported for global variables, nor required"}, 2, false,
		},
		{
			"package p\nforeign { @(static, static) a: int }\n", false, .None, false,
			{"Previous declaration of 'static'", "@(static) is not supported for global variables, nor required"}, 2, false,
		},
		{
			"package p\nforeign { @static a, b: int }\n", false, .None, false,
			{"@(static) is not supported for global variables, nor required", "@(static) is not supported for global variables, nor required"}, 2, true,
		},
		{
			"package p\nforeign { @(require_results) a: int }\n", false, .None, false,
			{"Unknown attribute element name 'require_results'", ""}, 1, false,
		},
	}
	for example in cases {
		bundle := check_text("foreign_attributes.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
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
		custom := [?]string{"mystery", "linkage"}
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
				if messages[index].message == "Invalid linkage 'bogus'. Valid kinds:" ||
				   messages[index].message == "Invalid linkage 'bad'. Valid kinds:" {
					expected := [?]string{"\tinternal", "\tstrong", "\tweak", "\tlink_once"}
					if testing.expect_value(t, len(messages[index].notes), len(expected)) {
						for note, note_index in messages[index].notes {testing.expect_value(t, note, expected[note_index])}
					}
				}
			}
			if example.grouped {
				for message, index in messages[:example.count] {
					span := message.primary
					testing.expect(t, example.text[int(span.start):int(span.end)] == ("a" if index == 0 else "b"))
				}
			}
		}
	}
}
