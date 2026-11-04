package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_bool_numeric and m3generics_group_bool_no_match.
@(test)
retained_generic_group_isolates_incompatible_boolean_trials :: proc(t: ^testing.T) {
	for example, example_index in ([?]struct {text: string, reject: bool}{
		{"package p\na :: proc \"contextless\"(x: i32) -> i32 {return x}\nb :: proc \"contextless\"(x: bool) -> bool {return x}\ng :: proc{a, b}\nu :: proc(){_ = g(true); _ = g(1)}\n", false},
		{"package p\na :: (proc \"contextless\"(x: i32) -> i32 {return (x)})\nb :: (proc \"contextless\"(x: bool) -> bool {return (x)})\ng :: (proc{a, b})\nu :: proc(){_ = (g)((true)); _ = (g)((1))}\n", false},
		{"package p\na :: proc \"contextless\"(x: i32) {}\nb :: proc \"contextless\"(x: f32) {}\ng :: proc{a, b}\nu :: proc(){g(true)}\n", true},
		{"package p\na :: (proc \"contextless\"(x: i32) {})\nb :: (proc \"contextless\"(x: f32) {})\ng :: (proc{a, b})\nu :: proc(){(g)((true))}\n", true},
		{"package p\na :: proc \"contextless\"(x: i32, y: int) -> int {return 1}\nb :: proc \"contextless\"(x: b32, y: f32) -> bool {return true}\ng :: proc{a, b}\nu :: proc(){_ = g(true, 1)}\n", true},
		{"package p\na :: (proc \"contextless\"(x: i32, y: int) -> int {return 1})\nb :: (proc \"contextless\"(x: b32, y: f32) -> bool {return true})\ng :: (proc{a, b})\nu :: proc(){_ = (g)((true), (1))}\n", true},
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
		declarations: [4]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 4) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			paths := [?]semantic.Retained_Source_Location_File{{file = 1, path = "input.odin"}}
			messages: [2]diagnostic.Message
			notes: [8]string
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], source_location_files = paths[:], diagnostics = &sink,
				number_reader = number_reader, text_reader = reader,
			}
			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			for declaration in declarations[:2] {
				input.node, input.retention_owner = declaration.declaration, declaration.symbol
				signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declaration.symbol, &report)
				testing.expect_value(t, signature_error, semantic.Error.None)
				testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declaration.symbol, signature), semantic.Error.None)
				testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declaration.symbol, .Value), semantic.Error.None)
			}
			input.node, input.retention_owner = declarations[2].declaration, 0
			_, group_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
			testing.expect_value(t, group_error, semantic.Error.None)
			calls := 0
			for node, index in nodes {
				if node.kind != .Call_Expression {continue}
				input.node = syntax.Node_ID(index + 1)
				value, error := semantic.check_retained_expression(input, &report)
				if example.reject {
					testing.expect_value(t, error, semantic.Error.None)
					testing.expect(t, value.mode == .No_Value || value.mode == .Value)
				} else if testing.expectf(t, error == .None, "call %v error %v, first %v at %v", calls, error, report.first_kind, report.first) {
					testing.expect_value(t, value.mode, semantic.Addressing_Mode.Value)
					expected_name := "bool" if calls == 0 else "i32"
					expected, _ := semantic.lookup_name(artifact, universe, expected_name)
					expected_type, _ := semantic.symbol_type(artifact, expected)
					equal, equal_error := semantic.types_equal(artifact, value.type, expected_type)
					testing.expect_value(t, equal_error, semantic.Error.None)
					testing.expect(t, equal)
				}
				calls += 1
			}
			testing.expect_value(t, calls, 1 if example.reject else 2)
			testing.expect_value(t, sink.message_count, 1 if example.reject else 0)
			if example.reject && sink.message_count == 1 {
				expected := "Cannot convert untyped value 'true' to 'i32' from 'untyped bool'"
				if example_index % 2 == 1 {
					expected = "Cannot convert untyped value '(true)' to 'i32' from 'untyped bool'"
				}
				testing.expect_value(t, messages[0].message, expected)
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
