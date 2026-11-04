package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(private="package")
retained_generic_aggregate_value_parameters_test :: proc(t: ^testing.T, text: string, lossy := false) {
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	calls: [8]syntax.Node_ID
	count := 0
	for node, i in nodes {
		if node.kind == .Call_Expression && count < len(calls) {
			calls[count] = syntax.Node_ID(i + 1)
			count += 1
		}
	}
	expected_count := 8 if lossy else 6
	if !testing.expect_value(t, count, expected_count) {return}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [10]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect(t, collection_error == .None && collected.count == expected_count + 2) {return}
	for i in 0..<2 {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[i]), semantic.Error.None)
	}
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	text_reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader, text_reader = text_reader}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, number_reader = reader, text_reader = text_reader,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	values: [6]semantic.Retained_Operand
	for call, i in calls[:6] {
		input.node = call
		value, error := semantic.check_retained_expression(input, &report)
		if !testing.expectf(t, error == .None, "call %d: %v at %v", i, error, report.first_kind) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Type)
		values[i] = value
	}
	for offset in ([?]int{0, 3}) {
		testing.expect(t, values[offset].type == values[offset + 1].type)
		testing.expect(t, values[offset].type != values[offset + 2].type)
	}
	if lossy {
		for call in calls[6:] {
			input.node = call
			_, error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		}
	}
}

// Reference: m3_generic_bool_parameters.
@(test)
retained_generic_aggregate_boolean_parameters :: proc(t: ^testing.T) {
	text := "package p\nS :: struct(B: bool, T: typeid) {x: T}\nU :: union(B: bool, T: typeid) {T}\na :: S(true, int)\nb :: S(!false, int)\nc :: S(false, int)\nd :: U(true, int)\ne :: U(!false, int)\nf :: U(false, int)\n"
	retained_generic_aggregate_value_parameters_test(t, text)
}

// Reference: m3_generic_float_parameters.
@(test)
retained_generic_aggregate_float_parameters :: proc(t: ^testing.T) {
	text := "package p\nS :: struct(A: f32, T: typeid) {x: T}\nU :: union(A: f32, T: typeid) {T}\na :: S(1.0, int)\nb :: S(1, int)\nc :: S(1.5, int)\nd :: U(1.0, int)\ne :: U(1, int)\nf :: U(1.5, int)\ng :: S(16777217.0, int)\nh :: U(0.1, int)\n"
	retained_generic_aggregate_value_parameters_test(t, text, true)
}

// Reference: m3_generic_string_parameters.
@(test)
retained_generic_aggregate_string_parameters :: proc(t: ^testing.T) {
	text := "package p\nS :: struct(A: string, T: typeid) {x: T}\nU :: union(A: string, T: typeid) {T}\na :: S(\"a\", int)\nb :: S(`a`, int)\nc :: S(\"b\", int)\nd :: U(\"a\", int)\ne :: U(`a`, int)\nf :: U(\"b\", int)\n"
	retained_generic_aggregate_value_parameters_test(t, text)
}
