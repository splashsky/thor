package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_syntax_simd and m3generics_syntax_simd_conflict.
@(test)
retained_generic_syntax_deduces_simd_count :: proc(t: ^testing.T) {
	text := "#simd[$N]$T"
	snapshot, snapshot_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 5}},
		{kind = .Open_Bracket, span = {1, 5, 6}}, {kind = .Dollar, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 7, 8}}, {kind = .Close_Bracket, span = {1, 8, 9}},
		{kind = .Dollar, span = {1, 9, 10}}, {kind = .Identifier, span = {1, 10, 11}},
		{kind = .EOF, span = {1, 11, 11}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 9}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 11}, tokens = {0, 8}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
		{kind = .Array_Type, parent = 2, span = {1, 5, 11}, tokens = {2, 8}},
		{kind = .Type_Parameters, parent = 5, span = {1, 5, 9}, tokens = {2, 6}},
		{kind = .Polymorphic_Type, parent = 6, span = {1, 6, 8}, tokens = {3, 5}},
		{kind = .Operator, parent = 7, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Name, parent = 7, span = {1, 7, 8}, tokens = {4, 5}},
		{kind = .Polymorphic_Type, parent = 5, span = {1, 9, 11}, tokens = {6, 8}},
		{kind = .Operator, parent = 10, span = {1, 9, 10}, tokens = {6, 7}},
		{kind = .Name, parent = 10, span = {1, 10, 11}, tokens = {7, 8}},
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
	scope, _ := artifact_scope(artifact, 0, .Package)
	element, _ := retained_typed_basic(artifact, .F32)
	actual, _ := retained_simd_type(artifact, element, 4)
	wrong, _ := retained_simd_type(artifact, element, 8)
	array, _ := artifact_array(artifact, element, 4)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	header := Retained_Generic_Header{}
	defer delete(header.names)
	proven, proof_error := retained_generic_declaration_type(input, 2, &header, 0)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, proven)
	testing.expect(t, header.polymorphic)
	testing.expect_value(t, len(header.names), 2)
	pattern := Retained_Group_Pattern{}
	defer delete(pattern.nodes)
	defer delete(pattern.bindings)
	_, pattern_error := retained_group_pattern_type(input, 2, &pattern, 0)
	testing.expect_value(t, pattern_error, Error.Uncovered_Construct)
	report: Uncovered_Report
	bindings: [2]Retained_Polymorphic_Syntax_Binding
	count := 0
	matched, error := retained_deduce_polymorphic_syntax(input, 2, actual, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, matched)
	testing.expect_value(t, count, 2)
	testing.expect_value(t, bindings[0].name, "N")
	testing.expect_value(t, bindings[0].count, u64(4))
	testing.expect_value(t, bindings[1].name, "T")
	matched, error = retained_deduce_polymorphic_syntax(input, 2, wrong, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, bindings[0].count, u64(4))
	matched, error = retained_deduce_polymorphic_syntax(input, 2, array, bindings[:], &count, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, matched, false)
	testing.expect_value(t, count, 2)
}
