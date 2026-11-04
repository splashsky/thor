package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_value_array_mismatch.
@(test)
retained_generic_call_reports_value_array_mismatch :: proc(t: ^testing.T) {
	text := "package main\nf :: proc($N: $T, xs: [N]$E) -> T {return N}\na: [4]i32\nmain :: proc() {_ = f(3, a)}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	declarations: [3]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 3) {return}
	for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
	element_name, _ := semantic.lookup_name(artifact, universe, "i32")
	element, _ := semantic.symbol_type(artifact, element_name)
	array, _ := semantic.artifact_array(artifact, element, 4)
	testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[1].symbol, array), semantic.Error.None)
	testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[1].symbol, .Variable), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = number_reader, text_reader = reader}}
	messages: [2]diagnostic.Message
	storage: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot, description = default_check_description(),
		scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
		number_reader = number_reader, text_reader = reader, retention_owner = declarations[2].symbol,
	}
	for node, index in nodes {if node.kind == .Call_Expression {input.node = syntax.Node_ID(index + 1); break}}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expectf(t, error == .None, "call: %v at %v", error, report.first_kind)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
	call, call_error := syntax.node(tree, input.node)
	testing.expect_value(t, call_error, syntax.Error.None)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{input.node, call.span})
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Cannot determine polymorphic type from parameter: '[4]i32' to '[3]$E'")
		position, position_error := source.locate(bundle.snapshot, messages[0].primary.start)
		testing.expect_value(t, position_error, source.Error.None)
		testing.expect_value(t, position.line, 4)
		testing.expect_value(t, position.column, 26)
	}
	input.diagnostics = nil
	_, uncovered := semantic.check_retained_expression(input, &report)
	testing.expect_value(t, uncovered, semantic.Error.Uncovered_Construct)
}
