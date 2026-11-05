package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_generic_proc_parameter and its wrapped form.
@(test)
retained_generic_nested_procedure_uses_outer_type_binding :: proc(t: ^testing.T) {
	text := "proc(T)->bool"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Close_Paren, span = {1, 6, 7}},
		{kind = .Arrow, span = {1, 7, 9}}, {kind = .Identifier, span = {1, 9, 13}},
		{kind = .EOF, span = {1, 13, 13}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 7}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 7}, tokens = {1, 4}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {4, 5}},
		{kind = .Result_List, parent = 2, span = {1, 9, 13}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 9, 13}, tokens = {5, 6}},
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
	scope, _ := artifact_scope(artifact, universe, .File)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	header := Retained_Generic_Header{polymorphic = true}
	defer delete(header.names)
	append(&header.names, Retained_Generic_Header_Name{name = "T", polymorphic_type = true})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	proven, error := retained_generic_declaration_type(input, 2, &header, 0)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, proven)
	testing.expect_value(t, len(header.names), 1)
	header.names[0].polymorphic_type = false
	header.names[0].type_parameter = true
	proven, error = retained_generic_declaration_type(input, 2, &header, 0)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, proven)
}

// Reference: m3fmt_generic_nested_binding and its wrapped form.
@(test)
retained_generic_nested_result_binds_outer_type :: proc(t: ^testing.T) {
	text := "proc(T)->$U"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 6}}, {kind = .Close_Paren, span = {1, 6, 7}},
		{kind = .Arrow, span = {1, 7, 9}}, {kind = .Dollar, span = {1, 9, 10}},
		{kind = .Identifier, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 8}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 11}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 7}, tokens = {1, 4}},
		{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {4, 5}},
		{kind = .Result_List, parent = 2, span = {1, 9, 11}, tokens = {5, 7}},
		{kind = .Polymorphic_Type, parent = 8, span = {1, 9, 11}, tokens = {5, 7}},
		{kind = .Operator, parent = 9, span = {1, 9, 10}, tokens = {5, 6}},
		{kind = .Name, parent = 9, span = {1, 10, 11}, tokens = {6, 7}},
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
	header := Retained_Generic_Header{polymorphic = true}
	defer delete(header.names)
	append(&header.names, Retained_Generic_Header_Name{name = "T", polymorphic_type = true})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	proven, error := retained_generic_declaration_type(input, 2, &header, 0)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, proven)
	if testing.expect_value(t, len(header.names), 2) {
		testing.expect_value(t, header.names[1].name, "U")
		testing.expect(t, header.names[1].polymorphic_type)
	}
}
