package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_ternary_deferred_call and m3expr_conditional_enum_calls.
@(test)
retained_enum_conditional_with_call_requires_deferred_metadata :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "x if true else f()", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Kw_If, span = {1, 2, 4}, origin = 1},
		{kind = .Identifier, span = {1, 5, 9}, origin = 2}, {kind = .Kw_Else, span = {1, 10, 14}, origin = 3},
		{kind = .Identifier, span = {1, 15, 16}, origin = 4}, {kind = .Open_Paren, span = {1, 16, 17}, origin = 5},
		{kind = .Close_Paren, span = {1, 17, 18}, origin = 6}, {kind = .EOF, span = {1, 18, 18}, origin = 7},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 8}},
		{kind = .Conditional_Expression, parent = 1, span = {1, 0, 18}, tokens = {0, 7}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 5, 9}, tokens = {2, 3}},
		{kind = .Operator, parent = 2, span = {1, 10, 14}, tokens = {3, 4}},
		{kind = .Call_Expression, parent = 2, span = {1, 15, 18}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 15, 16}, tokens = {4, 5}},
		{kind = .Argument_List, parent = 7, span = {1, 16, 18}, tokens = {5, 7}},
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
	scope, _ := artifact_scope(artifact, universe, .Package)
	members, _ := artifact_scope(artifact, scope, .Block)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	base, _ := retained_typed_basic(artifact, .Int)
	enum_type, _ := retained_enum_type(artifact, members, base, description)
	named, _ := artifact_distinct(artifact, enum_type)
	if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
	if !testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", named, {}), Error.None) {return}
	procedure, procedure_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	data := (^Retained_Checker_Data)(checker)
	_, x_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = named})
	_, f_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	if !testing.expect_value(t, x_error, Error.None) || !testing.expect_value(t, f_error, Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, expected_type = named,
	}
	report: Uncovered_Report
	_, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_total, u64(1))

	declaration_text := "f::proc \"contextless\" () -> E {return .A}"
	declaration_snapshot, declaration_error := source.create_snapshot(2, "declaration", declaration_text, context.allocator)
	if !testing.expect_value(t, declaration_error, source.Error.None) {return}
	defer source.destroy_snapshot(&declaration_snapshot)
	declaration_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {2, 0, 1}}, {kind = .Colon, span = {2, 1, 2}},
		{kind = .Colon, span = {2, 2, 3}}, {kind = .Kw_Proc, span = {2, 3, 7}},
		{kind = .String, span = {2, 8, 21}}, {kind = .Open_Paren, span = {2, 22, 23}},
		{kind = .Close_Paren, span = {2, 23, 24}}, {kind = .Arrow, span = {2, 25, 27}},
		{kind = .Identifier, span = {2, 28, 29}}, {kind = .Open_Brace, span = {2, 30, 31}},
		{kind = .Kw_Return, span = {2, 31, 37}}, {kind = .Dot, span = {2, 38, 39}},
		{kind = .Identifier, span = {2, 39, 40}}, {kind = .Close_Brace, span = {2, 40, 41}},
		{kind = .EOF, span = {2, 41, 41}},
	}
	declaration_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 41}, tokens = {0, 15}},
		{kind = .Value_Declaration, parent = 1, span = {2, 0, 41}, tokens = {0, 14}},
		{kind = .Name, parent = 2, span = {2, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {2, 3, 41}, tokens = {3, 14}},
		{kind = .Expression_List, parent = 4, span = {2, 3, 41}, tokens = {3, 14}},
		{kind = .Procedure_Expression, parent = 5, span = {2, 3, 41}, tokens = {3, 14}},
	}
	declaration_tree, declaration_tree_error := syntax.create_tree(declaration_snapshot, declaration_tokens[:], declaration_nodes[:], context.allocator)
	if !testing.expect_value(t, declaration_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&declaration_tree)
	file, _ := artifact_scope(artifact, scope, .File)
	callee, _ := artifact_symbol(artifact, "f", scope, .Procedure, procedure, false, {2, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, file, {callee, 2, 2, 0}), Error.None)
	testing.expect_value(t, retained_register_resolved_entity(checker, callee, .Value), Error.None)
	files := [?]Retained_Declaration_File{{file = 2, scope = file, snapshot = declaration_snapshot, tree = declaration_tree}}
	input.scope, input.declaration_files = file, files[:]
	value, checked_error := check_retained_expression(input, &report)
	testing.expect_value(t, checked_error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.type, named)
}
