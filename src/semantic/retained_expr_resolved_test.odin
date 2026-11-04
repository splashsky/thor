package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_resolved_entities.
@(test)
retained_resolved_entities_follow_lookup_and_package_visibility :: proc(t: ^testing.T) {
	text := "x f d.x d.f"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 2, 3}, origin = 1},
		{kind = .Identifier, span = {1, 4, 5}, origin = 2}, {kind = .Dot, span = {1, 5, 6}, origin = 3},
		{kind = .Identifier, span = {1, 6, 7}, origin = 4}, {kind = .Identifier, span = {1, 8, 9}, origin = 5},
		{kind = .Dot, span = {1, 9, 10}, origin = 6}, {kind = .Identifier, span = {1, 10, 11}, origin = 7},
		{kind = .EOF, span = {1, 11, 11}, origin = 8},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 9}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 2, 3}, tokens = {1, 2}},
		{kind = .Selector_Expression, parent = 1, span = {1, 4, 7}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {2, 3}},
		{kind = .Operator, parent = 4, span = {1, 5, 6}, tokens = {3, 4}},
		{kind = .Name, parent = 4, span = {1, 6, 7}, tokens = {4, 5}},
		{kind = .Selector_Expression, parent = 1, span = {1, 8, 11}, tokens = {5, 8}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 8, 9}, tokens = {5, 6}},
		{kind = .Operator, parent = 8, span = {1, 9, 10}, tokens = {6, 7}},
		{kind = .Name, parent = 8, span = {1, 10, 11}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	dep, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	integer, _ := artifact_integer(artifact, true, 32)
	procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	x, _ := artifact_symbol(artifact, "x", pkg, .Variable, integer, false, {})
	f, _ := artifact_symbol(artifact, "f", pkg, .Procedure, procedure, false, {})
	dx, _ := artifact_symbol(artifact, "x", dep, .Variable, integer, false, {})
	df, _ := artifact_symbol(artifact, "f", dep, .Procedure, procedure, false, {})
	owner, _ := artifact_symbol(artifact, "owner", pkg, .Constant, 0, false, {})
	_, import_error := collect_retained_import(checker, file, dep, "d", {1, 4, 5})
	if !testing.expect_value(t, import_error, Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = snapshot,
		node = 2, retention_owner = owner, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, unresolved_error := check_retained_expression(input, &report)
	testing.expect_value(t, unresolved_error, Error.Uncovered_Construct)
	for binding in ([?]struct {symbol: Symbol_ID, mode: Addressing_Mode}{
		{x, .Variable}, {f, .Value}, {dx, .Variable}, {df, .Value},
	}) {
		testing.expect_value(t, retained_register_resolved_entity(checker, binding.symbol, binding.mode), Error.None)
		testing.expect_value(t, retained_register_resolved_entity(checker, binding.symbol, binding.mode), Error.None)
	}
	for item in ([?]struct {node: syntax.Node_ID, symbol: Symbol_ID, mode: Addressing_Mode, type: Type_ID}{
		{2, x, .Variable, integer}, {3, f, .Value, procedure},
		{4, dx, .Variable, integer}, {8, df, .Value, procedure},
	}) {
		input.node = item.node
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, item.mode)
		testing.expect_value(t, value.symbol, item.symbol)
		testing.expect_value(t, value.type, item.type)
		node, _ := syntax.node(tree, item.node)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{item.node, node.span})
	}
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 4)
	block, _ := artifact_scope(artifact, file, .Block)
	local, _ := artifact_symbol(artifact, "x", block, .Variable, integer, false, {})
	testing.expect_value(t, retained_register_lexical_operand(checker, local, .Value), Error.None)
	input.node, input.scope = 2, block
	value, shadow_error := check_retained_expression(input, &report)
	testing.expect_value(t, shadow_error, Error.None)
	testing.expect_value(t, value.symbol, local)
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	private_dep, _ := artifact_scope(artifact, 0, .Package)
	private_x, _ := artifact_symbol(artifact, "x", private_dep, .Variable, integer, true, {})
	testing.expect_value(t, retained_register_resolved_entity(checker, private_x, .Variable), Error.None)
	other_file, _ := artifact_scope(artifact, pkg, .File)
	_, private_import_error := collect_retained_import(checker, other_file, private_dep, "d", {1, 4, 5})
	testing.expect_value(t, private_import_error, Error.None)
	input.node, input.scope = 4, other_file
	_, private_error := check_retained_expression(input, &report)
	testing.expect_value(t, private_error, Error.Uncovered_Construct)
	input.scope = file
	input.node = 2
	other, _ := artifact_integer(artifact, false, 32)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, x, other), Error.None)
	_, stale_error := check_retained_expression(input, &report)
	testing.expect_value(t, stale_error, Error.Invalid_Value)
	testing.expect_value(t, artifact_assign_symbol_type(artifact, x, integer), Error.None)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, x, .Type_Name), Error.None)
	_, stale_kind_error := check_retained_expression(input, &report)
	testing.expect_value(t, stale_kind_error, Error.Invalid_Value)
}

@(test)
retained_resolved_entity_registration_rejects_unproven_shapes :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	block, _ := artifact_scope(artifact, pkg, .Block)
	integer, _ := artifact_integer(artifact, true, 32)
	global, _ := artifact_symbol(artifact, "x", pkg, .Variable, integer, false, {})
	local, _ := artifact_symbol(artifact, "x", block, .Variable, integer, false, {})
	untyped, _ := artifact_symbol(artifact, "y", pkg, .Variable, 0, false, {})
	bad_proc, _ := artifact_symbol(artifact, "f", pkg, .Procedure, integer, false, {})
	testing.expect_value(t, retained_register_resolved_entity(checker, local, .Variable), Error.Invalid_Scope)
	testing.expect_value(t, retained_register_resolved_entity(checker, untyped, .Variable), Error.Invalid_Type)
	testing.expect_value(t, retained_register_resolved_entity(checker, bad_proc, .Value), Error.Invalid_Kind)
	testing.expect_value(t, retained_register_resolved_entity(checker, global, .Type), Error.Invalid_Kind)
	testing.expect_value(t, retained_register_resolved_entity(checker, global, .Variable), Error.None)
	testing.expect_value(t, retained_register_resolved_entity(checker, global, .Value), Error.Invalid_Value)
}

// Reference: m3expr_resolved_entities.
@(test)
retained_resolved_procedure_reaches_call_dispatch :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {return}
	params, _ := artifact_scope(f.artifact, 0, .Block)
	results, _ := artifact_scope(f.artifact, 0, .Block)
	procedure, error := retained_proc_type(f.artifact, params, results, "contextless")
	if !testing.expect_value(t, error, Error.None) {return}
	symbol, _ := artifact_symbol(f.artifact, "f", f.scope, .Procedure, procedure, false, {})
	input := retained_builtin_test_input(&f)
	report: Uncovered_Report
	_, before := check_retained_expression(input, &report)
	testing.expect_value(t, before, Error.Uncovered_Construct)
	testing.expect_value(t, retained_register_resolved_entity(f.checker, symbol, .Value), Error.None)
	result, after := check_retained_expression(input, &report)
	testing.expect_value(t, after, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
}
