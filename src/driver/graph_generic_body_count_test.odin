package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_generic_body_checks_inferred_array_count :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nf :: proc(x: [$N]$T) {_ = 3; _ = N; _ = x}\n",
		"package p\nf :: (proc(x: [($N)]($T)) {_ = (3); _ = (N); _ = (x)})\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		declarations: [1]semantic.Collected_Declaration
		_, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		testing.expect_value(t, collect_error, semantic.Error.None)
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		files[0].number_reader = {user_data = &bundle, decode = graph_decode_number_literal}
		messages: [2]diagnostic.Message
		notes: [4]string
		storage: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), scratch = context.allocator,
			diagnostics = &sink, number_reader = files[0].number_reader,
		}
		procedure, literal := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, index in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(index + 1)}
			if node.kind == .Literal_Expression {literal = syntax.Node_ID(index + 1)}
		}
		report: semantic.Uncovered_Report
		input.node = literal
		count, count_error := semantic.check_retained_expression(input, &report)
		testing.expect_value(t, count_error, semantic.Error.None)
		int_symbol, _ := semantic.lookup_name(artifact, universe, "int")
		int_type, _ := semantic.symbol_type(artifact, int_symbol)
		bindings := [?]semantic.Retained_Polymorphic_Binding{{"N", count}, {"T", {mode = .Type, type = int_type}}}
		input.node, input.polymorphic_bindings = procedure, bindings[:]
		body_error := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, body_error == .None, "body error %v, first %v at %v", body_error, report.first_kind, report.first)
		testing.expect_value(t, sink.message_count, 0)
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
