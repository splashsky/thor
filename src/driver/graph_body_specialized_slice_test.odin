package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3_body_specialized_slice and m3_body_specialized_slice_wrapped.
@(test)
retained_body_binds_specialized_slice_parameters :: proc(t: ^testing.T) {
	for text in ([2]string{
		"package p\nf :: proc(x: $T/[]$E) {_ = x}\n",
		"package p\nf :: (proc(x: ($T/[]($E))) {_ = (x)})\n",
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
		messages: [2]diagnostic.Message
		notes: [4]string
		storage: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		procedure := syntax.Node_ID(0)
		for node, index in nodes {
			if node.kind == .Procedure_Expression {procedure = syntax.Node_ID(index + 1)}
		}
		int_symbol, _ := semantic.lookup_name(artifact, universe, "int")
		int_type, _ := semantic.symbol_type(artifact, int_symbol)
		float_symbol, _ := semantic.lookup_name(artifact, universe, "f32")
		float_type, _ := semantic.symbol_type(artifact, float_symbol)
		slice, _ := semantic.artifact_slice(artifact, int_type)
		named, _ := semantic.artifact_distinct(artifact, slice)
		bindings := [?]semantic.Retained_Polymorphic_Binding{
			{"T", {mode = .Type, type = named}}, {"E", {mode = .Type, type = int_type}},
		}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = procedure, snapshot = bundle.snapshot,
			retention_owner = declarations[0].symbol, declaration_files = files[:],
			description = default_check_description(), scratch = context.allocator,
			diagnostics = &sink, polymorphic_bindings = bindings[:],
		}
		report: semantic.Uncovered_Report
		error := semantic.retained_check_procedure_body(input, &report)
		testing.expectf(t, error == .None, "body: %v at %v", error, report.first_kind)
		testing.expect_value(t, sink.message_count, 0)
		bindings[1].value.type = float_type
		report = {}
		error = semantic.retained_check_procedure_body(input, &report)
		testing.expect_value(t, error, semantic.Error.Uncovered_Construct)
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
