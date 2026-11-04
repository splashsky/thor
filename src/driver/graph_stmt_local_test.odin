package driver

import "../semantic"
import "../syntax"
import "core:testing"

@(test)
retained_block_locals_use_full_file_tree :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, vet: bool, error: semantic.Error}{
		{"package p\nmain :: proc() {x := 1; _ = 2}\n", false, .None},
		{"package p\nmain :: proc() {x := size_of(int); _ = x}\n", false, .None},
		{"package p\nmain :: proc() {x := (size_of(int)); _ = x}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; y := x; _ = y}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; _, _ = x, 2}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; x = 2; _ = x}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; y := 2; x, y = y, x; x, _ = 3, 4; _, y = 5, 6; x, x = 7, 8}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; y := 2.5; x, y = 3, 4.5}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; y := 2.5; x, y = y, x}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 8; y := 2; x += y; x -= y; x *= y; x /= y; x %= y; x %%= y; x &= y; x |= y; x ~= y; x &~= y}\n", false, .None},
		{"package p\nmain :: proc() {x := 1; x += 2}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; x /= 2}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; y := 2.5; x += y}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; y := 2; x <<= y}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; y := 2; defer x += y}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; {x := 3; x = 4}; x = 2}\n", false, .None},
		{"package p\nmain :: proc() {x := 1 < 2; for x {_ = x}}\n", false, .None},
		{"package p\nmain :: proc() {for {_ = 1}}\n", false, .None},
		{"package p\nmain :: proc() {for {x := 1}}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {if 1 < 2 {x := 1}}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {for 1 < 2 {}}\n", false, .None},
		{"package p\nmain :: proc() {for ;; {}}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {_, _ = 1, 2, 3}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; x, missing = 2, 3}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; defer x, _ = 2, 3}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; x = 1.5}\n", false, .Uncovered_Construct},
		{"package p\nmain :: proc() {x := 1; defer x = 2}\n", false, .Uncovered_Construct},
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
		universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
		scope, _ := semantic.artifact_scope(artifact, universe, .Procedure)
		checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
		defer semantic.destroy_retained_checker(&checker)
		if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}), semantic.Error.None) {return}
		input := semantic.Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
			description = default_check_description(),
			number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
			scratch = context.allocator,
		}
		if example.vet {input.options.vet = {.Unused_Variables}}
		report: semantic.Uncovered_Report
		got := semantic.check_retained_statement(input, &report)
		testing.expectf(t, got == example.error, "%q: got %v, wanted %v", example.text, got, example.error)
	}
}

@(test)
retained_assignment_to_input_parameter_fails_closed :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(x: int) {x = 2}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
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
	type, type_error := semantic.artifact_integer(artifact, true, 64)
	if !testing.expect_value(t, type_error, semantic.Error.None) {return}
	symbol, symbol_error := semantic.artifact_symbol(artifact, "x", scope, .Variable, type, false, {})
	if !testing.expect_value(t, symbol_error, semantic.Error.None) {return}
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	testing.expect_value(t, semantic.retained_register_lexical_operand(checker, symbol, .Value), semantic.Error.None)
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = block, snapshot = bundle.snapshot,
		description = default_check_description(),
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
		scratch = context.allocator,
	}
	report: semantic.Uncovered_Report
	testing.expect_value(t, semantic.check_retained_statement(input, &report), semantic.Error.Uncovered_Construct)
}
