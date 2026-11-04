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

	// Reference: m3generics_group_nested_siblings.
	@(test)
	retained_generic_group_recovers_valid_siblings :: proc(t: ^testing.T) {
		text := "package main\nints :: proc(x: int) {}\nfloats :: proc(x: f32) {}\ninner :: proc{ints, floats}\nouter :: proc{inner, ints, floats}\nmain :: proc() {x: bool; z: int; outer(z); outer(x)}\n"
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
		runtime, _ := semantic.artifact_scope(artifact, 0, .Package)
		members, _ := semantic.artifact_scope(artifact, 0, .Block)
		context_type, _ := semantic.artifact_struct(artifact, members)
		_, _ = semantic.artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
		declarations: [5]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if !testing.expect_value(t, collection_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 5) {return}
		for declaration in declarations {testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		locations := [?]semantic.Retained_Source_Location_File{{file = 1, path = "main.odin"}}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
			source_location_files = locations[:], runtime_scope = runtime, context_availability = .Available,
		}
		report: semantic.Uncovered_Report
		for declaration in declarations[:2] {
			input.node, input.retention_owner = declaration.declaration, declaration.symbol
			signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, declaration.symbol, &report)
			if !testing.expect_value(t, signature_error, semantic.Error.None) {return}
			testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declaration.symbol, signature), semantic.Error.None)
			testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declaration.symbol, .Value), semantic.Error.None)
		}
		input.node, input.retention_owner = declarations[2].declaration, 0
		_, inner_error := semantic.retained_resolve_declaration(input, declarations[2].symbol, &report)
		if !testing.expect_value(t, inner_error, semantic.Error.None) {return}
		input.node = declarations[3].declaration
		_, missing_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
		testing.expect_value(t, missing_error, semantic.Error.Uncovered_Construct)
		short_messages: [1]diagnostic.Message
		short_text: [1]u8
		short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
		input.diagnostics = &short_sink
		_, exhausted := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
		testing.expect_value(t, exhausted, semantic.Error.Exhausted)
		kind, kind_error := semantic.symbol_kind(artifact, declarations[3].symbol)
		testing.expect_value(t, kind_error, semantic.Error.None)
		testing.expect_value(t, kind, semantic.Symbol_Kind.Constant)
		messages: [2]diagnostic.Message
		notes: [8]string
		storage: [4096]u8
		limit_sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:], error_limit = 1, error_count = 1}
		input.diagnostics = &limit_sink
		_, limit_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
		testing.expect_value(t, limit_error, semantic.Error.Diagnostic_Limit)
		kind, kind_error = semantic.symbol_kind(artifact, declarations[3].symbol)
		testing.expect_value(t, kind_error, semantic.Error.None)
		testing.expect_value(t, kind, semantic.Symbol_Kind.Constant)
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input.diagnostics = &sink
		value, group_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
		if !testing.expect_value(t, group_error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Procedure_Group)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Expected a valid entity name in procedure group, got identifier")
			testing.expect_value(t, messages[0].primary.start, u64(105))
		}
		for binding in ([?]struct {name, type_name: string}{{"x", "bool"}, {"z", "int"}}) {
			type_symbol, _ := semantic.lookup_name(artifact, universe, binding.type_name)
			value_type, _ := semantic.symbol_type(artifact, type_symbol)
			symbol, _ := semantic.artifact_symbol(artifact, binding.name, file, .Variable, value_type, false, {})
			testing.expect_value(t, semantic.retained_register_resolved_entity(checker, symbol, .Variable), semantic.Error.None)
		}
		calls := 0
		for node, index in nodes {
			if node.kind != .Call_Expression {continue}
			input.node = syntax.Node_ID(index + 1)
			call, call_error := semantic.check_retained_expression(input, &report)
			testing.expect_value(t, call_error, semantic.Error.None)
			if calls == 0 {testing.expect_value(t, call.mode, semantic.Addressing_Mode.No_Value)}
			calls += 1
		}
		testing.expect_value(t, calls, 2)
		if testing.expect_value(t, sink.message_count, 2) {
			testing.expect_value(t, messages[1].message, "No procedures or ambiguous call for procedure group 'outer' that match with the given arguments")
			if testing.expect_value(t, len(messages[1].notes), 5) {
				testing.expect_value(t, messages[1].notes[0], "\tGiven argument types:")
				testing.expect_value(t, messages[1].notes[1], "\t • bool")
				testing.expect_value(t, messages[1].notes[2], "Did you mean one of the following overloads?")
				testing.expect_value(t, messages[1].notes[3], "\tmain.ints   :: proc(x: int) at main.odin(2:1)")
				testing.expect_value(t, messages[1].notes[4], "\tmain.floats :: proc(x: f32) at main.odin(3:1)")
			}
		}
	}
