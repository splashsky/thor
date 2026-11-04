package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_duplicate_cyclic_struct_variants :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, current: u64}{
		{"package p\nA :: union{struct{a:A},struct{a:A}}\n", "Duplicate variant type 'struct {a: invalid type}'", 33},
		{"package p\nA :: union{[2]struct{a:[3]A,b:int},[2]struct{a:[3]A,b:int}}\n", "Duplicate variant type '[2]struct {a: [3]invalid type, b: int}'", 45},
	}) {
		retained_duplicate_cyclic_struct_case(t, example.text, example.message, example.current)
	}
}

@(private="package")
retained_duplicate_cyclic_struct_case :: proc(t: ^testing.T, text, message: string, current: u64) {
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
	defer check_free(&bundle)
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
	declarations: [1]semantic.Collected_Declaration
	collected, collection_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect(t, collection_error == .None && collected.count == 1) {return}
	testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{{
		file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}}
	messages: [16]diagnostic.Message
	labels: [2]diagnostic.Label
	storage: [2048]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = storage[:], error_limit = 10}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	report: semantic.Uncovered_Report
	_, limit_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
	testing.expect_value(t, sink.message_count, 10)
	sink = {messages = messages[:], labels = labels[:], text = storage[:]}
	operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	if !testing.expectf(t, error == .None, "got %v at %v", error, report.first_kind) ||
	   !testing.expect_value(t, sink.message_count, 11) {return}
	testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
	testing.expect_value(t, messages[10].message, message)
	testing.expect_value(t, messages[10].primary.start, current)
	if testing.expect_value(t, len(messages[10].labels), 1) {
		testing.expect_value(t, messages[10].labels[0].span.start, u64(21))
	}
}
