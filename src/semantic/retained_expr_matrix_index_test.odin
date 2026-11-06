package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_matrix_index_checks_both_coordinates :: proc(t: ^testing.T) {
	for example in ([?]struct {indirect, variable, bad_base, bad_index, covered: bool}{
		{covered = true},
		{variable = true, covered = true},
		{indirect = true, covered = true},
		{bad_base = true},
		{bad_index = true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "m[i,j]", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Bracket, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .Comma, span = {1, 3, 4}, origin = 3},
			{kind = .Identifier, span = {1, 4, 5}, origin = 4},
			{kind = .Close_Bracket, span = {1, 5, 6}, origin = 5},
			{kind = .EOF, span = {1, 6, 6}, origin = 6},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Matrix_Index_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Subscript, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {4, 5}},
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
		universe, _ := artifact_scope(artifact, 0, .Universe)
		pkg, _ := artifact_scope(artifact, universe, .Package)
		scope, _ := artifact_scope(artifact, pkg, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		boolean, _ := retained_typed_basic(artifact, .Bool)
		element, _ := retained_typed_basic(artifact, .F32)
		base, _ := retained_matrix_type(artifact, element, 2, 3, false)
		if example.indirect {base, _ = artifact_pointer(artifact, base)}
		if example.bad_base {base = integer}
		m, _ := artifact_symbol(artifact, "m", scope, .Variable, base, false, {})
		i, _ := artifact_symbol(artifact, "i", scope, .Variable, integer, false, {})
		j, _ := artifact_symbol(artifact, "j", scope, .Variable, boolean if example.bad_index else integer, false, {})
		mode := Addressing_Mode.Variable if example.variable else Addressing_Mode.Value
		if !testing.expect_value(t, retained_register_lexical_operand(checker, m, mode), Error.None) ||
		   !testing.expect_value(t, retained_register_lexical_operand(checker, i, .Value), Error.None) ||
		   !testing.expect_value(t, retained_register_lexical_operand(checker, j, .Value), Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Variable if example.variable || example.indirect else Addressing_Mode.Value)
		testing.expect_value(t, result.type, element)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, nodes[1].span})
	}
}
