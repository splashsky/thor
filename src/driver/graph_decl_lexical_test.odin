package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3decl_lexical_constants.
@(test)
retained_local_constants_resolve_in_declaring_scope :: proc(t: ^testing.T) {
	text := "package p\nx :: 9\nmain :: proc() {\n x :: y\n y :: 42\n { x :: 11; y :: 77; _ = x; _ = y }\n typed: i8 : 1\n recursive :: recursive\n _ = x\n _ = typed\n}\n"
	bundle := check_text("local.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
	nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
	tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	file, _ := semantic.artifact_scope(artifact, pkg, .File)
	procedure, _ := semantic.artifact_scope(artifact, file, .Procedure)
	block, _ := semantic.artifact_scope(artifact, procedure, .Block)
	inner, _ := semantic.artifact_scope(artifact, block, .Block)
	other_file, _ := semantic.artifact_scope(artifact, pkg, .File)
	other_block, _ := semantic.artifact_scope(artifact, other_file, .Block)
	declarations: [6]semantic.Collected_Declaration
	found := 0
	for node, i in nodes {
		if node.kind != .Local_Declaration {continue}
		if !testing.expect(t, found < len(declarations)) {return}
		node_id := syntax.Node_ID(i + 1)
		names_id, names_error := syntax.first_child(tree, node_id)
		if !testing.expect_value(t, names_error, syntax.Error.None) || !testing.expect(t, names_id != 0) {return}
		name_id, name_error := syntax.first_child(tree, names_id)
		if !testing.expect_value(t, name_error, syntax.Error.None) || !testing.expect(t, name_id != 0) {return}
		name, _ := syntax.node(tree, name_id)
		if !testing.expect_value(t, name.kind, syntax.Kind.Name) {return}
		scope := inner if found == 2 || found == 3 else block
		name_text := text[int(name.span.start):int(name.span.end)]
		symbol, symbol_error := semantic.artifact_symbol(artifact, name_text, scope, .Constant, 0, false, name.span)
		if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		declarations[found] = {symbol, 1, node_id, 0}
		found += 1
	}
	if !testing.expect_value(t, found, len(declarations)) {return}
	for declaration in declarations {
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.Invalid_Scope)
		if !testing.expect_value(t, semantic.retained_register_lexical_declaration(checker, file, declaration), semantic.Error.None) {return}
		testing.expect_value(t, semantic.retained_register_lexical_declaration(checker, file, declaration), semantic.Error.None)
	}
	wrong_symbol, _ := semantic.artifact_symbol(artifact, "wrong", other_block, .Constant, 0, false, {1, 0, 1})
	testing.expect_value(t, semantic.retained_register_lexical_declaration(checker, file, {wrong_symbol, 1, declarations[0].declaration, 0}), semantic.Error.Invalid_Scope)
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		 number_reader = {user_data = &bundle, decode = graph_decode_number_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = inner, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	for example in ([?]struct {index: int, want: string}{{0, "42"}, {2, "11"}, {3, "77"}, {4, "1"}}) {
		operand, resolution_error := semantic.retained_resolve_declaration(input, declarations[example.index].symbol, &report)
		if !testing.expect_value(t, resolution_error, semantic.Error.None) ||
		   !testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Constant) {return}
		output: [32]u8
		formatted, format_error := semantic.retained_exact_format(checker, operand.exact, 32, output[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, example.want)
	}
	messages: [4]diagnostic.Message
	message_text: [128]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
	input.diagnostics = &sink
	_, cycle_error := semantic.retained_resolve_declaration(input, declarations[5].symbol, &report)
	testing.expect_value(t, cycle_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
}
