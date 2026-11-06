package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_enum_prior and its wrapped form.
@(test)
retained_enum_initializer_resolves_prior_member :: proc(t: ^testing.T) {
	text := "enum {A,B=A,C}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Enum, span = {1, 0, 4}}, {kind = .Open_Brace, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .Comma, span = {1, 7, 8}},
		{kind = .Identifier, span = {1, 8, 9}}, {kind = .Assign, span = {1, 9, 10}},
		{kind = .Identifier, span = {1, 10, 11}}, {kind = .Comma, span = {1, 11, 12}},
		{kind = .Identifier, span = {1, 12, 13}}, {kind = .Close_Brace, span = {1, 13, 14}},
		{kind = .EOF, span = {1, 14, 14}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 14}, tokens = {0, 11}},
		{kind = .Enum_Type, parent = 1, span = {1, 0, 14}, tokens = {0, 10}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 5, 14}, tokens = {1, 10}},
		{kind = .Enum_Field, parent = 4, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 6, 7}, tokens = {2, 3}},
		{kind = .Enum_Field, parent = 4, span = {1, 8, 11}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 8, 9}, tokens = {4, 5}},
		{kind = .Operator, parent = 7, span = {1, 9, 10}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 10, 11}, tokens = {6, 7}},
		{kind = .Enum_Field, parent = 4, span = {1, 12, 13}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 12, 13}, tokens = {8, 9}},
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
	scope, _ := artifact_scope(artifact, 0, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	enum_type, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	for example in ([?]struct {name, expected: string}{{"A", "0"}, {"B", "0"}, {"C", "1"}}) {
		symbol, member_error := retained_enum_member(artifact, enum_type, example.name)
		if !testing.expect_value(t, member_error, Error.None) {return}
		value, value_error := retained_enum_member_exact(checker, enum_type, symbol)
		if !testing.expect_value(t, value_error, Error.None) {return}
		testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(value) - 1].value.components[0].text, example.expected)
	}
}
