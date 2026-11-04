package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_return_count_names_nominal_values :: proc(t: ^testing.T) {
	long_name := "Extremely_Long_Distinct_Type_Name_That_Is_Still_Valid_And_Must_Not_Be_Truncated_In_A_Return_Count_Diagnostic_Regardless_Of_Its_Length_0123456789"
	for example in ([?]struct {kind: int, name, spelling: string}{
		{0, "D", "D"},
		{0, long_name, long_name},
		{0, "", ""},
		{1, "", "[2]int"},
		{2, "", "[]int"},
		{3, "", "^int"},
		{4, "", "map[int]bool"},
		{5, "", "^[]bool"},
		{6, "D", ""},
		{7, "", "bit_set[1..=3]"},
	}) {
		text := "package p\nf :: proc(x: $T, y: $U) -> (U, U) {_ = y; return x}\nS :: bit_set[1..<4]\n"
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure, return_node, set_node := syntax.Node_ID(0), syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1)}
			if node.kind == .Return_Statement {return_node = syntax.Node_ID(i + 1)}
			if node.kind == .Bit_Set_Type {set_node = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, procedure != 0 && return_node != 0 && set_node != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		declarations: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
		for declaration in declarations {
			if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
		}
		int_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		integer, integer_error := semantic.symbol_type(artifact, int_symbol)
		if !testing.expect_value(t, integer_error, semantic.Error.None) {return}
		bool_symbol, bool_lookup_error := semantic.lookup_name(artifact, universe, "bool")
		if !testing.expect_value(t, bool_lookup_error, semantic.Error.None) {return}
		boolean, bool_error := semantic.symbol_type(artifact, bool_symbol)
		if !testing.expect_value(t, bool_error, semantic.Error.None) {return}
		value_type: semantic.Type_ID
		type_error: semantic.Error
		switch example.kind {
		case 0, 6:
			value_type, type_error = semantic.artifact_distinct(artifact, integer)
		case 1:
			value_type, type_error = semantic.artifact_array(artifact, integer, 2)
		case 2:
			value_type, type_error = semantic.artifact_slice(artifact, integer)
		case 3:
			value_type, type_error = semantic.artifact_pointer(artifact, integer)
		case 4:
			value_type, type_error = semantic.artifact_map(artifact, integer, boolean)
		case 5:
			value_type, type_error = semantic.artifact_slice(artifact, boolean)
		case 7:
			type_input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = set_node, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			}
			report: semantic.Uncovered_Report
			operand: semantic.Retained_Operand
			operand, type_error = semantic.check_retained_expression(type_input, &report)
			value_type = operand.type
		}
		if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		if example.name != "" {
			_, symbol_error := semantic.artifact_symbol(artifact, example.name, file, .Type_Name, value_type, false, {})
			if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		}
		if example.kind == 5 || example.kind == 6 {
			value_type, type_error = semantic.artifact_pointer(artifact, value_type)
			if !testing.expect_value(t, type_error, semantic.Error.None) {return}
		}
		bindings := [?]semantic.Retained_Polymorphic_Binding{
			{name = "T", value = {mode = .Type, type = value_type}},
			{name = "U", value = {mode = .Type, type = integer}},
		}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		buffer: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), diagnostics = &sink, scratch = context.allocator,
			polymorphic_bindings = bindings[:],
		}
		report: semantic.Uncovered_Report
		got := semantic.retained_check_procedure_body(input, &report)
		if example.spelling == "" {
			testing.expect_value(t, got, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			if !testing.expect_value(t, got, semantic.Error.None) || !testing.expect_value(t, sink.message_count, 1) {return}
			prefix := "Expected 2 return values, got 1 ("
			expected := make([]u8, len(prefix) + len(example.spelling) + 1)
			defer delete(expected)
			at := copy(expected, prefix)
			at += copy(expected[at:], example.spelling)
			expected[at] = ')'
			testing.expect_value(t, messages[0].message, string(expected))
			testing.expect_value(t, messages[0].primary, nodes[int(return_node) - 1].span)
		}
	}
}
