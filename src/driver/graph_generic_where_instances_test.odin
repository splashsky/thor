package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_proc_where_multiple_instances.
@(test)
retained_generic_where_combines_instance_findings :: proc(t: ^testing.T) {
	text := "package main\nf :: proc(x: $T) where false {}\nmain :: proc() {f(1); f(true)}\n"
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
	runtime, _ := semantic.artifact_scope(artifact, 0, .Package)
	members, _ := semantic.artifact_scope(artifact, 0, .Block)
	context_type, _ := semantic.artifact_struct(artifact, members)
	_, _ = semantic.artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
	declarations: [2]semantic.Collected_Declaration
	reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
	number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
	collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
	if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 2) {return}
	for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
	files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, number_reader = number_reader, text_reader = reader}}
	messages: [1]diagnostic.Message
	notes: [32]string
	storage: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
		diagnostics = &sink, number_reader = number_reader, text_reader = reader,
		runtime_scope = runtime, context_availability = .Available,
	}
	report: semantic.Uncovered_Report
	calls := 0
	for node, index in nodes {
		if node.kind != .Call_Expression {continue}
		input.node = syntax.Node_ID(index + 1)
		value, error := semantic.check_retained_expression(input, &report)
		testing.expectf(t, error == .None, "call %v: %v at %v", calls, error, report.first_kind)
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Invalid)
		calls += 1
	}
	testing.expect_value(t, calls, 2)
	if testing.expect_value(t, sink.message_count, 1) && testing.expect_value(t, len(messages[0].notes), 9) {
		testing.expect_value(t, messages[0].message, "'where' clause evaluated to false:\n\tfalse")
		testing.expect_value(t, messages[0].notes[2], "\t\tT :: int;")
		testing.expect_value(t, messages[0].notes[3], "input.odin(3:17) at caller location")
		testing.expect_value(t, messages[0].notes[4], "\tfalse")
		testing.expect_value(t, messages[0].notes[7], "\t\tT :: bool;")
		testing.expect_value(t, messages[0].notes[8], "input.odin(3:23) at caller location")
	}
}
