package driver

import "../semantic"
import "../diagnostic"
import "../syntax"
import "core:testing"

// Reference: m3decl_when_repeated_constant.
@(test)
retained_when_rechecks_cached_dependencies :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, shadowed, diagnostic: bool}{
		{"package p\nFlag :: !ODIN_BEDROCK\nwhen Flag { First :: 1 }\nwhen (Flag) { Second :: 2 }\n", false, false},
		{"package p\nFlag :: !ODIN_BEDROCK\nwhen Flag { First :: 1 }\nwhen (Flag) { Second :: 2 }\n", true, false},
		{"package p\n@(unknown) Flag :: !ODIN_BEDROCK\nwhen Flag { First :: 1 }\nwhen (Flag) { Second :: 2 }\n", false, true},
	}) {
		bundle := check_text("repeated.odin", example.text, context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil && bundle.complete && !bundle.has_errors) {return}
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
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}, {bedrock_known = true}), semantic.Error.None) {return}
		pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
		file, _ := semantic.artifact_scope(artifact, pkg, .File)
		initial: [2]semantic.Collected_Declaration
		collected, collect_error := semantic.collect_retained_pending_file_declarations(artifact, pkg, file, bundle.snapshot, tree, initial[:])
		if !testing.expect(t, collect_error == .None && collected.count == 1) {return}
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, file, initial[0]), semantic.Error.None) {return}
		when_node, next_error := syntax.first_child(tree, 1)
		for when_node != 0 && next_error == .None {
			node, node_error := syntax.node(tree, when_node)
			if !testing.expect_value(t, node_error, syntax.Error.None) {return}
			if node.kind == .When_Statement {break}
			when_node, next_error = syntax.next_sibling(tree, when_node)
		}
		if !testing.expect(t, next_error == .None && when_node != 0) {return}
		files := [?]semantic.Retained_Declaration_File{{file = 1, scope = file, snapshot = bundle.snapshot, tree = tree}}
		messages: [2]diagnostic.Message
		notes: [2]string
		text: [1024]u8
		sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = when_node, snapshot = bundle.snapshot,
			description = default_check_description(), scratch = context.allocator, diagnostics = &sink,
			declaration_files = files[:], conditional_sources_complete = true,
		}
		report: semantic.Uncovered_Report
		active: [2]semantic.Collected_Declaration
		count, error := semantic.retained_collect_when(input, active[:], &report)
		if !testing.expectf(t, error == .None && count == 1, "first: diagnostic=%v error=%v count=%d", example.diagnostic, error, count) {return}
		testing.expect_value(t, sink.message_count, 1 if example.diagnostic else 0)
		if example.shadowed {
			_, symbol_error := semantic.artifact_symbol(artifact, "ODIN_BEDROCK", file, .Constant, 0, false, {})
			if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
		}
		second, second_error := syntax.next_sibling(tree, input.node)
		for second != 0 && second_error == .None {
			node, node_error := syntax.node(tree, second)
			if !testing.expect_value(t, node_error, syntax.Error.None) {return}
			if node.kind == .When_Statement {break}
			second, second_error = syntax.next_sibling(tree, second)
		}
		if !testing.expect(t, second_error == .None && second != 0) {return}
		input.node = second
		count, error = semantic.retained_collect_when(input, active[1:], &report)
		if example.shadowed || example.diagnostic {
			testing.expectf(t, error == .Uncovered_Construct && count == 0, "shadowed: error=%v count=%d", error, count)
			testing.expect_value(t, sink.message_count, 1 if example.diagnostic else 0)
		} else {
			testing.expectf(t, error == .None && count == 1, "unchanged: error=%v count=%d", error, count)
		}
	}
}
