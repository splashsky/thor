package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_generic_body_checks_enum_switch :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package p\nE :: enum {A, B}\nf :: proc \"contextless\"(x: $T) {#partial switch x {case .A:}}\n",
		"package p\nE :: (enum {A, B})\nf :: (proc \"contextless\"(x: ($T)) {#partial switch (x) {case (.A):}})\n",
		"package p\nE :: enum {A, B}\nf :: proc \"contextless\"(x: $T) {switch x {case .A, .B:}}\n",
		"package p\nE :: (enum {A, B})\nf :: (proc \"contextless\"(x: ($T)) {switch (x) {case (.A), (.B):}})\n",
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
		declarations: [2]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 2) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			messages: [4]diagnostic.Message
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = declarations[0].declaration,
				snapshot = bundle.snapshot, description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], diagnostics = &sink, number_reader = number_reader, text_reader = reader,
			}
			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			enum_operand, enum_error := semantic.retained_resolve_declaration(input, declarations[0].symbol, &report)
			if testing.expect_value(t, enum_error, semantic.Error.None) {
				bindings := [?]semantic.Retained_Polymorphic_Binding{{name = "T", value = enum_operand}}
				input.polymorphic_bindings = bindings[:]
				input.retention_owner = declarations[1].symbol
				for node, index in nodes {
					if node.kind == .Procedure_Expression {input.node = syntax.Node_ID(index + 1); break}
				}
				report = {}
				error := semantic.retained_check_procedure_body(input, &report)
				testing.expectf(t, error == .None, "body: %v, first %v at %v", error, report.first_kind, report.first)
				testing.expect_value(t, sink.message_count, 0)
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
