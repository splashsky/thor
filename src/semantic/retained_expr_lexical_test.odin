package semantic

import "../source"
import "../syntax"
import "core:testing"

// Reference: m3expr_lexical_read.
@(test)
retained_identifier_reads_registered_lexical_operands :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "x", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}, origin = 1},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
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
	file, _ := artifact_scope(artifact, 0, .File)
	procedure, _ := artifact_scope(artifact, file, .Procedure)
	block, _ := artifact_scope(artifact, procedure, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	parameter, _ := artifact_symbol(artifact, "x", procedure, .Variable, integer, false, {})
	owner, _ := artifact_symbol(artifact, "owner", file, .Procedure, 0, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = block, node = 2, snapshot = snapshot,
		scratch = context.allocator, retention_owner = owner,
	}
	report: Uncovered_Report
	_, unregistered := check_retained_expression(input, &report)
	testing.expect_value(t, unregistered, Error.Uncovered_Construct)
	testing.expect_value(t, retained_register_lexical_operand(checker, parameter, .Value), Error.None)
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.type, integer)
	testing.expect_value(t, value.symbol, parameter)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 1}})
	dependency, dependency_error := retention_dependency_at(artifact, 0)
	testing.expect_value(t, dependency_error, Error.None)
	testing.expect_value(t, dependency.owner, owner)
	testing.expect_value(t, dependency.symbol, parameter)
	testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Reference)
	shadow, _ := artifact_symbol(artifact, "x", block, .Variable, boolean, false, {})
	_, shadow_error := check_retained_expression(input, &report)
	testing.expect_value(t, shadow_error, Error.Uncovered_Construct)
	testing.expect_value(t, retained_register_lexical_operand(checker, shadow, .Variable), Error.None)
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Variable)
	testing.expect_value(t, value.type, boolean)
	testing.expect_value(t, value.symbol, shadow)
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
}
