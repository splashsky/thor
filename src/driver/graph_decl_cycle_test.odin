package driver

import "../diagnostic"
import "../semantic"
import "../source"
import "../syntax"
import "core:testing"

@(test)
retained_declaration_cycles_report_complete_findings :: proc(t: ^testing.T) {
	text := "package p\nx :: a\na :: b\nb :: a\nu :: -u\ntyped: i8 : typed\nprefix: i8 : independent\nindependent :: independent\n"
	bundle := check_text("cycle.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
	declarations: [7]semantic.Collected_Declaration
	collected, collect_error := semantic.collect_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
	if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, len(declarations)) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, declaration), semantic.Error.None) {return}
	}


	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree,
		 number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		 text_reader = {user_data = &bundle, decode = graph_decode_text_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 1, snapshot = bundle.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	short_messages: [2]diagnostic.Message
	short_text: [256]u8
	short_messages[0] = {code = "SEM016", severity = .Error, primary = {1, 0, 0}, message = "prior"}
	short_text[0] = 'x'
	short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:], message_count = 1, text_count = 1}
	input.diagnostics = &short_sink
	_, short_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	testing.expect_value(t, short_error, semantic.Error.Exhausted)
	testing.expect_value(t, short_sink.message_count, 1)
	testing.expect_value(t, short_sink.text_count, 1)
	testing.expect_value(t, short_messages[0].message, "prior")
	testing.expect_value(t, short_text[0], u8('x'))
	messages: [8]diagnostic.Message
	message_text: [1024]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
	input.diagnostics = &sink
	operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
	expected := [?]struct{message: string, span: source.Span}{
		{"Illegal declaration cycle of `a`", {1, 17, 17}},
		{"\tb refers to", {1, 24, 24}},
		{"Invalid declaration value 'a'", {1, 15, 16}},
		{"Invalid declaration value 'b'", {1, 22, 23}},
		{"Invalid declaration value 'a'", {1, 29, 30}},
	}
	if !testing.expect_value(t, sink.message_count, len(expected)) {return}
	for want, i in expected {
		testing.expect_value(t, messages[i].message, want.message)
		testing.expect_value(t, messages[i].primary, want.span)
		testing.expect_value(t, messages[i].severity, diagnostic.Severity.Error)
	}
	again, again_error := semantic.retained_resolve_declaration(input, declarations[1].symbol, &report)
	testing.expect_value(t, again_error, semantic.Error.None)
	testing.expect_value(t, again.mode, semantic.Addressing_Mode.Invalid)
	testing.expect_value(t, sink.message_count, len(expected))
	no_sink := input
	no_sink.diagnostics = nil
	_, no_sink_error := semantic.retained_resolve_declaration(no_sink, declarations[1].symbol, &report)
	testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
	_, unsupported := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	testing.expect_value(t, unsupported, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, len(expected))
	typed, typed_error := semantic.retained_resolve_declaration(input, declarations[4].symbol, &report)
	testing.expect_value(t, typed_error, semantic.Error.None)
	testing.expect_value(t, typed.mode, semantic.Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 7) {
		testing.expect_value(t, messages[5].message, "Illegal declaration cycle of `typed`")
		testing.expect_value(t, messages[6].message, "Invalid declaration value 'typed'")
	}
	_, prefix_error := semantic.retained_resolve_declaration(input, declarations[5].symbol, &report)
	testing.expect_value(t, prefix_error, semantic.Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 7)
}


@(test)
retained_declaration_cycles_restore_each_file :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\nx :: b\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package p\nb :: x\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	trees: [2]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		error: syntax.Error
		trees[i], error = syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, error, syntax.Error.None) {return}
	}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	files: [2]semantic.Retained_Declaration_File
	declarations: [2]semantic.Collected_Declaration
	for bundle, i in bundles {
		scope, _ := semantic.artifact_scope(artifact, pkg, .File)
		collected, error := semantic.collect_file_declarations(artifact, pkg, scope, bundle.snapshot, trees[i], declarations[i:i + 1])
		if !testing.expect_value(t, error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, scope, declarations[i]), semantic.Error.None) {return}
		files[i] = {file = source.File_ID(i + 1), scope = scope, snapshot = bundle.snapshot, tree = trees[i]}
	}
	messages: [4]diagnostic.Message
	text: [512]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = trees[0], scope = files[0].scope, node = 1, snapshot = first.snapshot,
		description = default_check_description(), scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
	}
	report: semantic.Uncovered_Report
	operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
	testing.expect_value(t, error, semantic.Error.None)
	testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Invalid)
	if !testing.expect_value(t, sink.message_count, 4) {return}
	testing.expect_value(t, messages[0].message, "Illegal declaration cycle of `x`")
	testing.expect_value(t, messages[0].primary, source.Span{1, 10, 10})
	testing.expect_value(t, messages[1].message, "\tb refers to")
	testing.expect_value(t, messages[1].primary, source.Span{2, 10, 10})
	testing.expect_value(t, messages[2].message, "Invalid declaration value 'b'")
	testing.expect_value(t, messages[2].primary, source.Span{1, 15, 16})
	testing.expect_value(t, messages[3].message, "Invalid declaration value 'x'")
	testing.expect_value(t, messages[3].primary, source.Span{2, 15, 16})
}
