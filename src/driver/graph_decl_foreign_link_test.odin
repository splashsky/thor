package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_foreign_member_link_name_and_affixes :: proc(t: ^testing.T) {
	for example in ([?]struct {
		block, member, name, message: string,
		valid: bool,
		error: semantic.Error,
	}{
		{"", "", "\"a\"", "", true, .None},
		{"@(link_prefix=\"pre_\", link_suffix=\"_s\")", "", "\"pre_a_s\"", "", true, .None},
		{"@(link_prefix=\"pre_\", link_suffix=\"_s\")", "@(link_prefix=\"local_\")", "\"local_a_s\"", "", true, .None},
		{"@(link_prefix=\"pre_\", link_suffix=\"_s\")", "@(link_name=\"x\")", "\"x\"", "", true, .None},
		{"", "@(link_name=\"x\", link_prefix=\"pre_\")", "\"x\"", "'link_name' and 'link_prefix' cannot be used together", false, .None},
		{"", "@(link_name=\"1bad\")", "\"1bad\"", "Invalid link name: 1bad", false, .None},
		{"", "@(link_name=1)", "\"a\"", "Expected a string value for 'link_name'", false, .None},
		{"", "@(link_name=\"x\", link_name=\"y\")", "\"x\"", "Previous declaration of 'link_name'", false, .None},
		{"", "@(link_name=\"雪\")", "", "", false, .Uncovered_Construct},
		{"", "@(link_name=missing)", "", "", false, .Uncovered_Construct},
	}) {
		for procedure in ([?]bool{true, false}) {
			kind := "a :: proc() ---" if procedure else "a: int"
			size := len("package p\n") + len(example.block) + len(" foreign { ") + len(example.member) + len(" ") + len(kind) + len(" }\n")
			buffer := make([]u8, size, context.allocator)
			defer delete(buffer, context.allocator)
			at := copy(buffer, "package p\n")
			at += copy(buffer[at:], example.block)
			at += copy(buffer[at:], " foreign { ")
			at += copy(buffer[at:], example.member)
			at += copy(buffer[at:], " ")
			at += copy(buffer[at:], kind)
			copy(buffer[at:], " }\n")
			text := string(buffer)
			bundle := check_text("foreign_link.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
			if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
			pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
			file, _ := semantic.artifact_scope(artifact, pkg, .File)
			reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
			declarations: [1]semantic.Collected_Declaration
			collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
			if !testing.expect(t, collect_error == .None && collected.count == 1) {return}
			if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			messages: [2]diagnostic.Message
			storage: [512]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				declaration_files = files[:], diagnostics = &sink, text_reader = reader,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
				description = default_check_description(), scratch = context.allocator,
			}

			for node, index in nodes {
				if node.kind == .Foreign_Block_Declaration {input.node = syntax.Node_ID(index + 1)}
			}
			report: semantic.Uncovered_Report
			attributes, valid, attributes_error := semantic.retained_check_foreign_block_attributes(input, &report)
			if !testing.expect(t, attributes_error == .None && valid) {return}
			input.node = declarations[0].declaration
			name, member_valid, error := semantic.retained_check_foreign_member_link_name(input, declarations[0].symbol, attributes, &report)
			testing.expect_value(t, error, example.error)
			testing.expect_value(t, member_valid, example.valid)
			if example.name != "" {
				formatted: [128]u8
				written, format_error := semantic.retained_exact_format(checker, name, len(formatted), formatted[:], context.allocator)
				testing.expect(t, format_error == .None && written == example.name)
			}
			if example.message == "" {
				testing.expect(t, sink.message_count == 0 && sink.error_count == 0)
			} else if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				if example.message == "'link_name' and 'link_prefix' cannot be used together" {
					span, span_error := semantic.symbol_span(artifact, declarations[0].symbol)
					testing.expect(t, span_error == .None && messages[0].primary.start == span.start &&
						messages[0].primary.end == span.start)
				}
			}
		}
	}
}

@(test)
retained_foreign_grouped_link_diagnostics :: proc(t: ^testing.T) {
	text := "package p\nforeign { @(link_name=1) a, b: int; @(link_name=\"x\", link_prefix=\"pre\") c, d: int }\n"
	bundle := check_text("foreign_grouped_link.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	declarations: [4]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect(t, collect_error == .None && collected.count == 4) {return}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	messages: [3]diagnostic.Message
	storage: [512]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		declaration_files = files[:], diagnostics = &sink, text_reader = reader,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		description = default_check_description(), scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	expected_counts := [?]int{1, 1, 2, 3}
	for declaration, index in declarations {
		if !testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None) {return}
		input.node = declaration.declaration
		_, valid, error := semantic.retained_check_foreign_member_link_name(input, declaration.symbol, {}, &report)
		testing.expect(t, error == .None && !valid)
		testing.expect_value(t, sink.message_count, expected_counts[index])
	}
	testing.expect_value(t, messages[0].message, "Expected a string value for 'link_name'")
	for message in messages[1:] {
		testing.expect_value(t, message.message, "'link_name' and 'link_prefix' cannot be used together")
	}
}
