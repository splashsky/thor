package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_block_locals_use_full_file_tree :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, vet: bool, error: semantic.Error}{
		{"package p\nmain :: proc() {x := 1; _ = 2}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; y := x; _ = y}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; _, _ = x, 2}\n", false, .None},
		{"package p\nmain :: proc() {_, _ = 1, 2, 3}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; x, _ = 2, 3}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; c :: x}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1}\n", true, .Uncovered_Construct},
		{"#+vet unused-variables\npackage p\nmain :: proc() {x := 1}\n", false, .Uncovered_Construct},
	}) {
		bundle := check_text("input.odin", example.text, context.allocator, Build_Config{"windows", "amd64"},
		                     inspect_package = true, file_id = 1, keep_parsed = true)
		defer check_free(&bundle)
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		tree, tree_error := syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		block := syntax.Node_ID(0)
		for node, i in nodes {
			if node.kind == .Block_Statement {block = syntax.Node_ID(i + 1); break}
		}
		if !testing.expect(t, block != 0) {return}
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
		defer semantic.destroy_artifact(&artifact)
		scope, _ := semantic.artifact_scope(artifact, 0, .Procedure)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		if example.vet {input.options.vet = {.Unused_Variables}}
		report: semantic.Uncovered_Report
		testing.expect_value(t, semantic.check_retained_statement(input, &report), example.error)
	}
}
