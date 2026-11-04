package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_declaration_defers_procedure_body :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nmain :: proc() {break}\n",
		"package p\nmain :: (proc() {break})\n",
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
		collected, collect_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if !testing.expect_value(t, collect_error, semantic.Error.None) || !testing.expect_value(t, collected.count, 1) {return}
		testing.expect_value(t, semantic.retained_register_declaration(checker, file, declarations[0]), semantic.Error.None)
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		notes: [2]string
		storage: [512]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = declarations[0].declaration, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, diagnostics = &sink, declaration_files = files[:],
		}
		report: semantic.Uncovered_Report
		operand, error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
		if testing.expect_value(t, error, semantic.Error.None) {
			testing.expect_value(t, operand.mode, semantic.Addressing_Mode.Value)
			testing.expect_value(t, operand.symbol, declarations[0].symbol)
			type, type_error := semantic.symbol_type(artifact, declarations[0].symbol)
			testing.expect_value(t, type_error, semantic.Error.None)
			testing.expect_value(t, type, operand.type)
			testing.expect_value(t, sink.message_count, 0)
			again, again_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			testing.expect_value(t, again_error, semantic.Error.None)
			testing.expect_value(t, again.type, operand.type)
			for node, index in nodes {
				if node.kind == .Procedure_Expression {input.node = syntax.Node_ID(index + 1); break}
			}
			input.retention_owner = declarations[0].symbol
			body_error := semantic.retained_check_procedure_body(input, &report)
			testing.expect_value(t, body_error, semantic.Error.None)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "'break' only allowed in non-inline loops or 'switch' statements")
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
