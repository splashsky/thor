package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_enum_switch_uses_complete_enum_cases :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, message: string, notes: [3]string}{
		{"package p\nE :: enum {A, B}\nmain :: proc() {#partial switch x {case .A:}}\n", "", {}},
		{"package p\nE :: enum {A, B}\nmain :: proc() {#partial switch x {case:}}\n", "", {}},
		{"package p\nE :: enum {A, B}\nmain :: proc() {switch x {case .A:}}\n", "Unhandled switch case: B\tSuggestion: Was '#partial switch' wanted?", {}},
		{"package p\nE :: enum {A, B}\nmain :: proc() {switch x {case .A, .B:}}\n", "", {}},
		{"package p\nE :: enum {A = 1, B = 1, C = 2}\nmain :: proc() {switch x {case .A, .C:}}\n", "", {}},
		{"package p\nE :: enum {A, B}\nmain :: proc() {switch x {case:}}\n", "Unhandled switch cases:", {"\tA", "\tB", "\tSuggestion: Was '#partial switch' wanted?"}},
		{"package p\nE :: enum {A, B}\nmain :: proc() {switch x {case x:}}\n", "Unhandled switch cases:", {"\tA", "\tB", "\tSuggestion: Was '#partial switch' wanted?"}},
		{"package p\nE :: enum {A = 1, B = 1, C = 2}\nmain :: proc() {switch x {case .C:}}\n", "Unhandled switch cases:", {"\tA", "\tB", "\tSuggestion: Was '#partial switch' wanted?"}},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		enum_node, statement := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Enum_Type {enum_node = syntax.Node_ID(i + 1)}
			if node.kind == .Control_Directive_Statement ||
			   node.kind == .Switch_Statement && statement == 0 {statement = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, enum_node != 0 && statement != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		messages: [8]diagnostic.Message
		labels: [8]diagnostic.Label
		notes: [8]string
		buffer: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], notes = notes[:], text = buffer[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = enum_node, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		enum_operand, enum_error := semantic.check_retained_expression(input, &report)
		if !testing.expect_value(t, enum_error, semantic.Error.None) ||
		   !testing.expect_value(t, enum_operand.mode, semantic.Addressing_Mode.Type) {return}
		symbol, symbol_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, enum_operand.type, false, {})
		if !testing.expect_value(t, symbol_error, semantic.Error.None) ||
		   !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Variable), semantic.Error.None) {return}
		input.node = statement
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == .None, "%q: got %v (first %v at %v)",
		                example.text, got, report.first_kind, report.first)
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			for node in nodes {
				if node.kind != .Switch_Statement {continue}
				expected := node.span
				if example.notes[0] == "" {expected.end = expected.start}
				testing.expect_value(t, messages[0].primary, expected)
				break
			}
			if example.notes[0] == "" {
				testing.expect_value(t, len(messages[0].notes), 0)
				output: [512]u8
				size, render_error := diagnostic.render_reference_text(messages[0], bundle.snapshot, false, false, output[:])
				testing.expect_value(t, render_error, diagnostic.Render_Error.None)
				testing.expect_value(t, string(output[:size]), "input.odin(3:17) Unhandled switch case: B\tSuggestion: Was '#partial switch' wanted? \n")
				size, render_error = diagnostic.render_reference_text(messages[0], bundle.snapshot, false, true, output[:], true)
				testing.expect_value(t, render_error, diagnostic.Render_Error.None)
				testing.expect_value(t, string(output[:size]), "input.odin:3:17: Unhandled switch case: B\tSuggestion: Was '#partial switch' wanted? \n")
			} else if testing.expect_value(t, len(messages[0].notes), len(example.notes)) {
				for note, i in example.notes {testing.expect_value(t, messages[0].notes[i], note)}
			}
			input.diagnostics = nil
			testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		}
	}
}
