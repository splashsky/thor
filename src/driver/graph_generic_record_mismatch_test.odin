package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3_record_constraint_mismatch and m3_record_pattern_mismatch, including wrapped forms.
@(test)
retained_generic_record_mismatch_diagnostics :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message, excerpt: string}{
		{"package p\nBox :: struct(E: typeid) {x: E}\nOther :: struct(E: typeid) {x: E}\nf :: proc(x: $T/Box($E)) {_ = x}\na: Other(int)\nmain :: proc() {f(a)}\n", "Argument's type 'Other($E=int)' does not satisfy the polymorphic constraint 'Box($E)'", "input.odin(6:19) Error: Argument's type 'Other($E=int)' does not satisfy the polymorphic constraint 'Box($E)' \n\tmain :: proc() {f(a)} \n\t                  ^ 'Other($E=int)' is not a 'Box($E)' \n"},
		{"package p\nBox :: struct(E: typeid) {x: E}\nOther :: struct(E: typeid) {x: E}\nf :: (proc(x: ($T/(Box)(($E)))) {_ = (x)})\na: (Other)((int))\nmain :: proc() {(f)((a))}\n", "Argument's type 'Other($E=int)' does not satisfy the polymorphic constraint 'Box($E)'", "input.odin(6:21) Error: Argument's type 'Other($E=int)' does not satisfy the polymorphic constraint 'Box($E)' \n\tmain :: proc() {(f)((a))} \n\t                    ^~^ 'Other($E=int)' is not a 'Box($E)' \n"},
		{"package p\nBox :: struct(E: typeid) {x: E}\nOther :: struct(E: typeid) {x: E}\nf :: proc(x: Box($E)) {_ = x}\na: Other(int)\nmain :: proc() {f(a)}\n", "Cannot determine polymorphic type from parameter: 'Other($E=int)' to 'Box($E)'", "input.odin(6:19) Error: Cannot determine polymorphic type from parameter: 'Other($E=int)' to 'Box($E)' \n\tmain :: proc() {f(a)} \n\t                  ^ \n"},
		{"package p\nBox :: struct(E: typeid) {x: E}\nOther :: struct(E: typeid) {x: E}\nf :: (proc(x: (Box)(($E))) {_ = (x)})\na: (Other)((int))\nmain :: proc() {(f)((a))}\n", "Cannot determine polymorphic type from parameter: 'Other($E=int)' to 'Box($E)'", "input.odin(6:21) Error: Cannot determine polymorphic type from parameter: 'Other($E=int)' to 'Box($E)' \n\tmain :: proc() {(f)((a))} \n\t                    ^~^ \n"},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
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
		declarations: [5]semantic.Collected_Declaration
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:])
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 5) {
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
			messages: [2]diagnostic.Message
			notes: [4]string
			storage: [1024]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				declaration_files = files[:], diagnostics = &sink, description = default_check_description(),
				scratch = context.allocator, retention_owner = declarations[4].symbol,
			}
			calls: [3]syntax.Node_ID
			call_count := 0
			for node, index in nodes {
				if node.kind == .Call_Expression && call_count < len(calls) {
					calls[call_count] = syntax.Node_ID(index + 1)
					call_count += 1
				}
			}
			if testing.expect_value(t, call_count, 3) {
				report: semantic.Uncovered_Report
				input.node = calls[1]
				record, error := semantic.check_retained_expression(input, &report)
				testing.expectf(t, error == .None, "record: %v at %v %v", error, report.first_kind, report.first)
				testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[3].symbol, record.type), semantic.Error.None)
				testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[3].symbol, .Variable), semantic.Error.None)
				input.node = calls[2]
				report = {}
				result, call_error := semantic.check_retained_expression(input, &report)
				testing.expectf(t, call_error == .None, "call: %v at %v %v", call_error, report.first_kind, report.first)
				if call_error == .None {testing.expect_value(t, result.mode, semantic.Addressing_Mode.Invalid)}
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
					testing.expect_value(t, messages[0].message, example.message)
					callee, _ := syntax.first_child(tree, calls[2])
					args, _ := syntax.next_sibling(tree, callee)
					argument, _ := syntax.first_child(tree, args)
					argument_node, _ := syntax.node(tree, argument)
					testing.expect_value(t, messages[0].primary, argument_node.span)
					rendered: [1024]u8
					count, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, rendered[:])
					if testing.expect_value(t, render_error, diagnostic.Render_Error.None) {
						testing.expect_value(t, string(rendered[:count]), example.excerpt)
					}
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
