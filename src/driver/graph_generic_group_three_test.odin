package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_generic_group_three_ambiguity :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, notes: [5]string, count: int}{
		{
			"package p\na :: proc(x: i32) {}\nb :: proc(x: u32) {}\nc :: proc(x: i16) {}\ng :: proc{a, b, c}\nu :: proc(){g(1)}\n",
			{"\tGiven argument types:", "\t • untyped integer", "\ta :: proc(x: i32) at input.odin(2:1)", "\tb :: proc(x: u32) at input.odin(3:1)", "\tc :: proc(x: i16) at input.odin(4:1)"}, 5,
		},
		{
			"package p\na :: proc(x: i32) {}\nb :: proc(x: f32) {}\nc :: proc(x: u32) {}\ng :: proc{a, b, c}\nu :: proc(){g(1)}\n",
			{"\tGiven argument types:", "\t • untyped integer", "\ta :: proc(x: i32) at input.odin(2:1)", "\tc :: proc(x: u32) at input.odin(4:1)", ""}, 4,
		},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [5]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 5) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			paths := [?]semantic.Retained_Source_Location_File{{file = 1, path = "input.odin"}}
			messages: [2]diagnostic.Message
			notes: [8]string
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], source_location_files = paths[:], diagnostics = &sink, number_reader = number_reader,
			}
			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			for declaration in declarations[:3] {
				input.node, input.retention_owner = declaration.declaration, declaration.symbol
				signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declaration.symbol, &report)
				testing.expect_value(t, signature_error, semantic.Error.None)
				testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declaration.symbol, signature), semantic.Error.None)
				testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declaration.symbol, .Value), semantic.Error.None)
			}
			input.node, input.retention_owner = declarations[3].declaration, 0
			_, group_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
			testing.expect_value(t, group_error, semantic.Error.None)
			for node, index in nodes {if node.kind == .Call_Expression {input.node = syntax.Node_ID(index + 1); break}}
			value, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.None)
			testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Ambiguous procedure group call 'g' that match with the given arguments")
				if testing.expect_value(t, len(messages[0].notes), example.count) {
					for i in 0..<example.count {testing.expect_value(t, messages[0].notes[i], example.notes[i])}
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
