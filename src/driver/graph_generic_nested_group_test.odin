package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_nested_rejection.
@(test)
retained_generic_group_rejects_nested_group :: proc(t: ^testing.T) {
	text := "package main\nidentity :: proc(x: $T) -> T {return x}\ninteger :: proc(x: int) -> int {return x}\ninner :: proc{identity, integer}\nouter :: proc{inner}\nmain :: proc() {}\n"
	bundle := check_text("main.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [5]semantic.Collected_Declaration
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 5) {return}
	for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		node = declarations[1].declaration, retention_owner = declarations[1].symbol,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declarations[1].symbol, &report)
	if !testing.expect_value(t, signature_error, semantic.Error.None) {return}
	testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[1].symbol, signature), semantic.Error.None)
	testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[1].symbol, .Value), semantic.Error.None)
	input.node, input.retention_owner = declarations[2].declaration, 0
	_, inner_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
	if !testing.expect_value(t, inner_error, semantic.Error.None) {return}
	input.node = declarations[3].declaration
	_, no_sink_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	report = {}
	value, error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Expected a valid entity name in procedure group, got identifier")
		testing.expect_value(t, messages[0].primary.start, u64(142))
		testing.expect_value(t, messages[0].primary.end, u64(147))
	}
}
