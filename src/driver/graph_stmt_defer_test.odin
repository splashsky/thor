package driver

import "../diagnostic"
import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_defer_checks_its_statement_in_full_file_tree :: proc(t: ^testing.T) {
	for example in ([?]struct {text, message: string, error: semantic.Error}{
		{"package p\nmain :: proc() {defer {_ = 1}}\n", "", .None},
		{"package p\nmain :: proc() {defer _ = 1}\n", "", .None},
		{"package p\nmain :: proc() {defer if true {}}\n", "", .None},
		{"package p\nmain :: proc() {defer 1}\n", "Expression is not used: '1'", .None},
		{"package p\nmain :: proc() {defer x := _}\n", "You cannot defer a declaration", .None},
		{"package p\nmain :: proc() {defer {return}}\n", "", .Uncovered_Construct},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		block, deferred := syntax.Node_ID(0), syntax.Node_ID(0)
		for node, i in nodes {
			if block == 0 && node.kind == .Block_Statement {block = syntax.Node_ID(i + 1)}
			if deferred == 0 && node.kind == .Defer_Statement {deferred = syntax.Node_ID(i + 1)}
		}
		if !testing.expect(t, block != 0 && deferred != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		messages: [2]diagnostic.Message
		text: [128]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(), diagnostics = &sink,
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		report: semantic.Uncovered_Report
		testing.expect_value(t, semantic.check_retained_statement(input, &report), example.error)
		if example.message == "" {
			testing.expect_value(t, sink.message_count, 0)
		} else if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			if example.message == "You cannot defer a declaration" {
				testing.expect_value(t, messages[0].primary.start, nodes[int(deferred) - 1].span.start)
				testing.expect_value(t, messages[0].primary.end, messages[0].primary.start)
			}
			input.diagnostics = nil
			testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
		}
	}
}
