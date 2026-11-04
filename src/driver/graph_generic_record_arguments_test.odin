package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(private="package")
Record_Argument_Finding :: struct {
	argument: int,
	message: string,
}

@(private="package")
record_argument_diagnostic_test :: proc(t: ^testing.T, text: string, findings: []Record_Argument_Finding) {
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	call := syntax.Node_ID(0)
	for node, i in nodes {if node.kind == .Call_Expression {call = syntax.Node_ID(i + 1)}}
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	checker, _ := semantic.create_retained_checker(artifact, context.allocator)
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	declarations: [2]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = reader}}
	messages: [8]diagnostic.Message
	storage: [2048]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = call, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		number_reader = reader, diagnostics = &sink,
	}
	report: semantic.Uncovered_Report
	value, error := semantic.check_retained_expression(input, &report)
	testing.expectf(t, error == .None, "error %v at %v", error, report.first_kind)
	if error != .None {return}
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
	if !testing.expect_value(t, sink.message_count, len(findings)) {return}
	callee, _ := syntax.first_child(tree, call)
	args, _ := syntax.next_sibling(tree, callee)
	for finding, i in findings {
		argument, _ := syntax.first_child(tree, args)
		for _ in 0..<finding.argument {argument, _ = syntax.next_sibling(tree, argument)}
		node, _ := syntax.node(tree, argument)
		testing.expect_value(t, messages[i].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[i].primary, node.span)
		testing.expect_value(t, messages[i].message, finding.message)
	}
}

// Reference: m3_record_type_arguments and m3_record_type_arguments_wrapped.
@(test)
retained_generic_record_reports_type_arguments :: proc(t: ^testing.T) {
	record_argument_diagnostic_test(t, "package p\nR :: struct(A, B, C: typeid) {}\nx :: R(true, 1, false)\n", []Record_Argument_Finding{
		{0, "Expected a type for the argument 'A', got true"},
		{1, "Expected a type for the argument 'B', got 1"},
		{2, "Expected a type for the argument 'C', got false"},
	})
	record_argument_diagnostic_test(t, "package p\nR :: struct(A, B, C: typeid) {}\nx :: (R)((int), (1), (bool))\n", []Record_Argument_Finding{
		{1, "Expected a type for the argument 'B', got (1)"},
	})
}
