package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_deferred_inline and its wrapped form.
@(test)
retained_deferred_target_accepts_inline_policy :: proc(t: ^testing.T) {
	text := "x::#force_inline proc(){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Hash, span = {1, 3, 4}},
		{kind = .Identifier, span = {1, 4, 16}}, {kind = .Kw_Proc, span = {1, 17, 21}},
		{kind = .Open_Paren, span = {1, 21, 22}}, {kind = .Close_Paren, span = {1, 22, 23}},
		{kind = .Open_Brace, span = {1, 23, 24}}, {kind = .Close_Brace, span = {1, 24, 25}},
		{kind = .EOF, span = {1, 25, 25}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 11}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 25}, tokens = {0, 10}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 25}, tokens = {3, 10}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 25}, tokens = {3, 10}},
		{kind = .Call_Policy_Expression, parent = 5, span = {1, 3, 25}, tokens = {3, 10}},
		{kind = .Operator, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Name, parent = 6, span = {1, 4, 16}, tokens = {4, 5}},
		{kind = .Procedure_Expression, parent = 6, span = {1, 17, 25}, tokens = {5, 10}},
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
	params, _ := artifact_scope(artifact, pkg, .Block)
	results, _ := artifact_scope(artifact, pkg, .Block)
	procedure, _ := retained_proc_type(artifact, params, results, "contextless")
	callee, _ := artifact_symbol(artifact, "x", pkg, .Procedure, procedure, false, {1, 0, 1})
	if !testing.expect_value(t, retained_register_declaration(checker, file, {callee, 1, 2, 0}), Error.None) {return}
	if !testing.expect_value(t, retained_register_resolved_entity(checker, callee, .Value), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = snapshot, node = 2,
		description = target.windows_amd64(), scratch = context.allocator, declaration_files = files[:],
	}
	free, error := retained_deferred_free_call(input, {mode = .Value, type = procedure, symbol = callee})
	testing.expect_value(t, error, Error.None)
	testing.expect(t, free)
}
