package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3generics_proc_where_count and m3generics_proc_where_count_false.
@(test)
retained_generic_where_uses_inferred_count_per_instance :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, array_count: u64, accepted, wrapped: bool}{
		{"package p\nf :: proc(a: [$N]$T) where N < 3 {}\nmain :: proc() { a: [2]i32; f(a) }\n", 2, true, false},
		{"package p\nf :: proc(a: [$N]$T) where N < 3 {}\nmain :: proc() { a: [3]i32; f(a) }\n", 3, false, false},
		{"package p\nf :: (proc(a: [($N)]($T)) where (N < 3) {})\nmain :: proc() { a: [3]i32; (f)((a)) }\n", 3, false, true},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		if !testing.expect(t, bundle.front_parsed != nil) {check_free(&bundle); return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {check_free(&bundle); return}
		pattern, clause, call := syntax.Node_ID(0), syntax.Node_ID(0), syntax.Node_ID(0)
		for node, index in nodes {
			#partial switch node.kind {
			case .Array_Type:
				if pattern == 0 {pattern = syntax.Node_ID(index + 1)}
			case .Where_Clause:
				clause = syntax.Node_ID(index + 1)
			case .Call_Expression:
				call = syntax.Node_ID(index + 1)
			}
		}
		callee, _ := syntax.first_child(tree, call)
		callee_node, _ := syntax.node(tree, callee)
		artifact, _ := semantic.create_artifact(context.allocator)
		checker, _ := semantic.create_retained_checker(artifact, context.allocator)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None)
		scope, _ := semantic.artifact_scope(artifact, universe, .Package)
		integer_symbol, _ := semantic.lookup_name(artifact, scope, "i32")
		integer, _ := semantic.symbol_type(artifact, integer_symbol)
		actual, _ := semantic.artifact_array(artifact, integer, example.array_count)
		messages: [2]diagnostic.Message
		notes: [8]string
		text: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		}
		report: semantic.Uncovered_Report
		bindings: [2]semantic.Retained_Polymorphic_Syntax_Binding
		count := 0
		matched, match_error := semantic.retained_deduce_polymorphic_syntax(input, pattern, actual, bindings[:], &count, &report)
		testing.expect_value(t, match_error, semantic.Error.None)
		testing.expect(t, matched)
		valid, where_error := semantic.retained_check_polymorphic_where(input, clause, bindings[:count], bundle.snapshot, callee_node.span, &report)
		testing.expect_value(t, where_error, semantic.Error.None)
		testing.expect_value(t, valid, example.accepted)
		testing.expect_value(t, sink.message_count, 0 if example.accepted else 1)
		if !example.accepted && sink.message_count == 1 {
			operator, _ := syntax.first_child(tree, clause)
			list, _ := syntax.next_sibling(tree, operator)
			condition, _ := syntax.first_child(tree, list)
			condition_node, _ := syntax.node(tree, condition)
			expected := "'where' clause evaluated to false:\n\tN < 3"
			if example.wrapped {expected = "'where' clause evaluated to false:\n\t(N < 3)"}
			testing.expect_value(t, messages[0].message, expected)
			testing.expect_value(t, messages[0].primary, condition_node.span)
			testing.expect_value(t, len(messages[0].notes), 5)
			if len(messages[0].notes) == 5 {
				testing.expect_value(t, messages[0].notes[2], "\t\tN :: 3;")
				testing.expect_value(t, messages[0].notes[3], "\t\tT :: i32;")
				testing.expect_value(t, messages[0].notes[4], "input.odin(3:29) at caller location")
			}
			input.diagnostics = nil
			_, without_sink := semantic.retained_check_polymorphic_where(input, clause, bindings[:count], bundle.snapshot, callee_node.span, &report)
			testing.expect_value(t, without_sink, semantic.Error.Uncovered_Construct)
			short_messages: [1]diagnostic.Message
			short_notes: [8]string
			short_text: [1]u8
			short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], notes = short_notes[:], text = short_text[:]}
			input.diagnostics = &short_sink
			_, short_error := semantic.retained_check_polymorphic_where(input, clause, bindings[:count], bundle.snapshot, callee_node.span, &report)
			testing.expect_value(t, short_error, semantic.Error.Exhausted)
			testing.expect_value(t, short_sink.message_count, 0)
			testing.expect_value(t, short_sink.text_count, 0)
		}
		semantic.destroy_retained_checker(&checker)
		semantic.destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		check_free(&bundle)
	}
}
