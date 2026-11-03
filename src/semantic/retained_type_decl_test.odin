package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_decl_type_shape_distinguishes_names_and_aliases :: proc(t: ^testing.T) {
	text := "#type (distinct int)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 5}, origin = 1},
		{kind = .Open_Paren, span = {1, 6, 7}, origin = 2},
		{kind = .Kw_Distinct, span = {1, 7, 15}, origin = 3},
		{kind = .Identifier, span = {1, 16, 19}, origin = 4},
		{kind = .Close_Paren, span = {1, 19, 20}, origin = 5},
		{kind = .EOF, span = {1, 20, 20}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 20}, tokens = {0, 7}},
		{kind = .Helper_Type, parent = 1, span = {1, 0, 20}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 6, 20}, tokens = {2, 6}},
		{kind = .Distinct_Type, parent = 5, span = {1, 7, 19}, tokens = {3, 5}},
		{kind = .Operator, parent = 6, span = {1, 7, 15}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 16, 19}, tokens = {4, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	base, nominal, error := retained_decl_type_shape(tree, 2)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(8))
	testing.expect(t, nominal)
	base, nominal, error = retained_decl_type_shape(tree, 8)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(8))
	testing.expect(t, !nominal)

	struct_snapshot, struct_source_error := source.create_snapshot(2, "record.odin", "struct {}", context.allocator)
	if !testing.expect_value(t, struct_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&struct_snapshot)
	struct_tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {2, 0, 6}, origin = 0},
		{kind = .Open_Brace, span = {2, 7, 8}, origin = 1},
		{kind = .Close_Brace, span = {2, 8, 9}, origin = 2},
		{kind = .EOF, span = {2, 9, 9}, origin = 3},
	}
	struct_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 9}, tokens = {0, 4}},
		{kind = .Struct_Type, parent = 1, span = {2, 0, 9}, tokens = {0, 3}},
		{kind = .Operator, parent = 2, span = {2, 0, 6}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {2, 7, 9}, tokens = {1, 3}},
	}
	struct_tree, struct_tree_error := syntax.create_tree(struct_snapshot, struct_tokens[:], struct_nodes[:], context.allocator)
	if !testing.expect_value(t, struct_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&struct_tree)
	base, nominal, error = retained_decl_type_shape(struct_tree, 2)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(2))
	testing.expect(t, nominal)
}

@(test)
retained_decl_type_shape_does_not_unwrap_nested_distinct :: proc(t: ^testing.T) {
	text := "^distinct int"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Pointer, span = {1, 0, 1}, origin = 0},
		{kind = .Kw_Distinct, span = {1, 1, 9}, origin = 1},
		{kind = .Identifier, span = {1, 10, 13}, origin = 2},
		{kind = .EOF, span = {1, 13, 13}, origin = 3},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 4}},
		{kind = .Pointer_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 3}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Distinct_Type, parent = 2, span = {1, 1, 13}, tokens = {1, 3}},
		{kind = .Operator, parent = 4, span = {1, 1, 9}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 10, 13}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	base, nominal, shape_error := retained_decl_type_shape(tree, 2)
	testing.expect_value(t, shape_error, Error.None)
	testing.expect_value(t, base, syntax.Node_ID(2))
	testing.expect(t, !nominal)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	_, resolve_error := retained_resolve_type(input, &report)
	testing.expect_value(t, resolve_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_first[int(syntax.Kind.Distinct_Type)], source.Span{1, 1, 13})
}

@(test)
retained_decl_type_allowed_rejects_forbidden_bases :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	dynamic_type, _ := retained_typed_basic(artifact, .Any)
	typeid_type, _ := retained_typed_basic(artifact, .Typeid)
	distinct_dynamic, _ := artifact_distinct(artifact, dynamic_type)
	for example in ([?]struct {id: Type_ID, allowed: bool}{
		{integer, true},
		{dynamic_type, false},
		{typeid_type, false},
		{distinct_dynamic, false},
	}) {
		allowed, error := retained_decl_type_allowed(artifact, example.id)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, allowed, example.allowed)
	}
}
