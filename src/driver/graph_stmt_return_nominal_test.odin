package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_return_count_names_nominal_values :: proc(t: ^testing.T) {
	for name in ([?]string{
		"D",
		"Extremely_Long_Distinct_Type_Name_That_Is_Still_Valid_And_Must_Not_Be_Truncated_In_A_Return_Count_Diagnostic_Regardless_Of_Its_Length_0123456789",
		"",
	}) {
		text := "package p\nf :: proc(x: $T, y: $U) -> (U, U) {_ = y; return x}\n"
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		procedure, return_node := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(i + 1)}
			if node.kind == .Return_Statement {return_node = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, procedure != 0 && return_node != 0) {return}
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
		declarations: [1]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None) {return}
		int_symbol, lookup_error := semantic.lookup_name(artifact, universe, "int")
		if !testing.expect_value(t, lookup_error, semantic.Error.None) {return}
		integer, integer_error := semantic.symbol_type(artifact, int_symbol)
		if !testing.expect_value(t, integer_error, semantic.Error.None) {return}
		named_type, distinct_error := semantic.artifact_distinct(artifact, integer)
		if !testing.expect_value(t, distinct_error, semantic.Error.None) {return}
		if name != "" {
			_, symbol_error := semantic.artifact_symbol(artifact, name, file, .Type_Name, named_type, false, {})
			if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		}
		bindings := [?]semantic.Retained_Polymorphic_Binding{
			{name = "T", value = {mode = .Type, type = named_type}},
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
		if name == "" {
			testing.expect_value(t, got, semantic.Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
		} else {
			if !testing.expect_value(t, got, semantic.Error.None) || !testing.expect_value(t, sink.message_count, 1) {return}
			prefix := "Expected 2 return values, got 1 ("
			expected := make([]u8, len(prefix) + len(name) + 1)
			defer delete(expected)
			at := copy(expected, prefix)
			at += copy(expected[at:], name)
			expected[at] = ')'
			testing.expect_value(t, messages[0].message, string(expected))
			testing.expect_value(t, messages[0].primary, nodes[int(return_node) - 1].span)
		}
	}
}
