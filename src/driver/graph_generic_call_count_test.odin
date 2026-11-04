package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_call_count_where and its wrapped form.
@(test)
retained_generic_call_infers_counts_and_evaluates_constraints :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string}{
		{"package p\nf :: proc \"contextless\"(x: [$N]$T) -> T where N < 3 {return N}\na: [2]int\nb: [3]int\nmain :: proc() {_ = f(a); _ = f(b)}\n", "'where' clause evaluated to false:\n\tN < 3"},
		{"package p\nf :: (proc \"contextless\"(x: [($N)]($T)) -> (T) where (N < 3) {return (N)})\na: [2]int\nb: [3]int\nmain :: proc() {_ = (f)((a)); _ = (f)((b))}\n", "'where' clause evaluated to false:\n\t(N < 3)"},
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
		declarations: [4]semantic.Collected_Declaration
		reader := semantic.Text_Literal_Reader{user_data = &bundle, decode = graph_decode_text_literal}
		number_reader := semantic.Number_Literal_Reader{user_data = &bundle, decode = graph_decode_number_literal}
		collected, collection_error := semantic.collect_retained_file_declarations(artifact, pkg, file, bundle.snapshot, tree, declarations[:], reader)
		if testing.expect_value(t, collection_error, semantic.Error.None) && testing.expect_value(t, collected.count, 4) {
			files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree, text_reader = reader, number_reader = number_reader}}
			messages: [2]diagnostic.Message
			notes: [8]string
			storage: [2048]u8
			sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = storage[:]}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = tree, scope = file, snapshot = bundle.snapshot,
				description = default_check_description(), scratch = context.allocator,
				declaration_files = files[:], diagnostics = &sink, number_reader = number_reader,
				text_reader = reader, retention_owner = declarations[3].symbol,
			}
			report: semantic.Uncovered_Report
			for declaration in declarations {
				testing.expect_value(t, semantic.retained_register_entity_declaration(checker, file, declaration), semantic.Error.None)
			}
			integer_symbol, _ := semantic.lookup_name(artifact, universe, "int")
			integer, _ := semantic.symbol_type(artifact, integer_symbol)
			for index in 1..=2 {
				array, array_error := semantic.artifact_array(artifact, integer, u64(index + 1))
				testing.expect_value(t, array_error, semantic.Error.None)
				testing.expect_value(t, semantic.artifact_assign_symbol_type(artifact, declarations[index].symbol, array), semantic.Error.None)
				testing.expect_value(t, semantic.retained_register_resolved_entity(checker, declarations[index].symbol, .Variable), semantic.Error.None)
			}
			calls := 0
			for node, index in nodes {
				if node.kind != .Call_Expression {continue}
				input.node = syntax.Node_ID(index + 1)
				result, error := semantic.check_retained_expression(input, &report)
				testing.expectf(t, error == .None, "call %v: got %v, first %v at %v", calls, error, report.first_kind, report.first)
				if error == .None {
					testing.expect_value(t, result.mode, semantic.Addressing_Mode.Value if calls == 0 else .Invalid)
				}
				calls += 1
			}
			testing.expect_value(t, calls, 2)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				if testing.expect_value(t, len(messages[0].notes), 5) {
					testing.expect_value(t, messages[0].notes[2], "\t\tN :: 3;")
					testing.expect_value(t, messages[0].notes[3], "\t\tT :: int;")
				}
			}
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
