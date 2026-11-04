package driver

import "../semantic"
import "../syntax"
import "core:testing"

// Reference: m3directive_checking_policy and m3directive_checking_policy_wrapped.
@(test)
retained_checking_directive_scopes_bounds_policy :: proc(t: ^testing.T) {
	text := "package p\nf :: proc(a: [3]int) {\n" +
		"    #no_bounds_check _ = a[3]\n" +
		"    #no_bounds_check _ = (a)[(3)]\n" +
		"    #no_bounds_check _ = a[3:1]\n" +
		"    #bounds_check {#no_bounds_check _ = a[4]}\n" +
		"    #no_bounds_check {#bounds_check _ = a[4]}\n" +
		"    #no_type_assert #bounds_check _ = a[1]\n}\n"
	bundle := check_text("input.odin", text, context.allocator, Build_Config{"windows", "amd64"},
	                     inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&bundle)
	if !testing.expect(t, bundle.front_parsed != nil) {return}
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
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scope, _ := semantic.artifact_scope(artifact, pkg, .Procedure)
	description := default_check_description()
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, description, {}), semantic.Error.None) {return}
	int_symbol, _ := semantic.lookup_name(artifact, universe, "int")
	int_type, _ := semantic.symbol_type(artifact, int_symbol)
	array, _ := semantic.artifact_array(artifact, int_type, 3)
	a, _ := semantic.artifact_symbol(artifact, "a", scope, .Variable, array, false, {})
	if !testing.expect_value(t, semantic.retained_register_lexical_operand(checker, a, .Variable), semantic.Error.None) {return}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = bundle.snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &bundle, decode = graph_decode_number_literal},
	}
	found := 0
	for node, i in nodes {
		if node.kind != .Checking_Statement {continue}
		parent := nodes[int(node.parent) - 1]
		if parent.kind == .Checking_Statement || parent.kind == .Block_Statement && parent.parent != 0 &&
		   nodes[int(parent.parent) - 1].kind == .Checking_Statement {continue}
		input.node = syntax.Node_ID(i + 1)
		report: semantic.Uncovered_Report
		got := semantic.check_retained_statement(input, &report)
		want := semantic.Error.Uncovered_Construct if found == 4 else semantic.Error.None
		testing.expectf(t, got == want, "directive %d: got %v, want %v", found, got, want)
		found += 1
	}
	testing.expect_value(t, found, 6)
}
