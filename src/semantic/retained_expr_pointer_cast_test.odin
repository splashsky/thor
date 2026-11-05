package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_pointer_identity_cast_respects_vet_policy :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "p", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .EOF, span = {1, 1, 1}},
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
	scope, _ := artifact_scope(artifact, 0, .Procedure)
	pointer, _ := retained_typed_basic(artifact, .Rawptr)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	value := Retained_Operand{mode = .Variable, type = pointer, provenance = {2, nodes[1].span}}
	report: Uncovered_Report
	converted, error := retained_cast_value(input, &report, value, pointer, true)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, converted.mode, Addressing_Mode.Value)
	testing.expect_value(t, converted.type, pointer)
	input.options.vet = {.Cast}
	_, vet_error := retained_cast_value(input, &report, value, pointer, true)
	testing.expect_value(t, vet_error, Error.Uncovered_Construct)
	_, call_error := retained_cast_value(input, &report, value, pointer, false)
	testing.expect_value(t, call_error, Error.None)
}
