package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_deferred_procedures_follow_trial_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	pkg, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, pkg, .Block)
	results, _ := artifact_scope(artifact, pkg, .Block)
	signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	owner, _ := artifact_symbol(artifact, "start", pkg, .Procedure, signature, false, {})
	target, _ := artifact_symbol(artifact, "finish", pkg, .Procedure, signature, false, {})
	input := Retained_Check_Input{checker = checker}
	deferred := Retained_Deferred_Procedure{owner = owner, target = target, kind = .No_Arguments}
	saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_deferred_procedure(input, signature, deferred), Error.None)
	testing.expect_value(t, retained_record_deferred_procedure(input, signature, deferred), Error.None)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		entries := (^Retained_Checker_Data)(trial).deferred_procedures
		if testing.expect_value(t, len(entries), 1) {
			testing.expect_value(t, entries[0].owner, owner)
			testing.expect_value(t, entries[0].target, target)
			testing.expect_value(t, entries[0].kind, Retained_Foreign_Deferred_Kind.No_Arguments)
		}
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).deferred_procedures), 0)
}

// Reference: m3expr_conditional_direct_calls.
@(test)
retained_optional_fallback_proves_direct_callee :: proc(t: ^testing.T) {
	text := "f() or_else x()"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Kw_Or_Else, span = {1, 4, 11}},
		{kind = .Identifier, span = {1, 12, 13}}, {kind = .Open_Paren, span = {1, 13, 14}},
		{kind = .Close_Paren, span = {1, 14, 15}}, {kind = .EOF, span = {1, 15, 15}},
	}

	// Reference: m3expr_or_else_deferred_call.
	@(test)
	retained_deferred_attribute_prevents_conditional_call_proof :: proc(t: ^testing.T) {
		text := "@(deferred_none=finish) x::proc \"contextless\" () -> int {return 1}"
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .At, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 15}}, {kind = .Assign, span = {1, 15, 16}},
			{kind = .Identifier, span = {1, 16, 22}}, {kind = .Close_Paren, span = {1, 22, 23}},
			{kind = .Identifier, span = {1, 24, 25}}, {kind = .Colon, span = {1, 25, 26}},
			{kind = .Colon, span = {1, 26, 27}}, {kind = .Kw_Proc, span = {1, 27, 31}},
			{kind = .String, span = {1, 32, 45}}, {kind = .Open_Paren, span = {1, 46, 47}},
			{kind = .Close_Paren, span = {1, 47, 48}}, {kind = .Arrow, span = {1, 49, 51}},
			{kind = .Identifier, span = {1, 52, 55}}, {kind = .Open_Brace, span = {1, 56, 57}},
			{kind = .Kw_Return, span = {1, 57, 63}}, {kind = .Integer, span = {1, 64, 65}},
			{kind = .Close_Brace, span = {1, 65, 66}}, {kind = .EOF, span = {1, 66, 66}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 66}, tokens = {0, 20}},
			{kind = .Attributed_Declaration, parent = 1, span = {1, 0, 66}, tokens = {0, 19}},
			{kind = .Attribute_List, parent = 2, span = {1, 0, 23}, tokens = {0, 6}},
			{kind = .Attribute_Group, parent = 3, span = {1, 0, 23}, tokens = {0, 6}},
			{kind = .Operator, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Attribute_Argument_List, parent = 4, span = {1, 1, 23}, tokens = {1, 6}},
			{kind = .Attribute_Entry, parent = 6, span = {1, 2, 22}, tokens = {2, 5}},
			{kind = .Name, parent = 7, span = {1, 2, 15}, tokens = {2, 3}},
			{kind = .Operator, parent = 7, span = {1, 15, 16}, tokens = {3, 4}},
			{kind = .Value_Region, parent = 7, span = {1, 16, 22}, tokens = {4, 5}},
			{kind = .Value_Declaration, parent = 2, span = {1, 24, 66}, tokens = {6, 19}},
			{kind = .Name, parent = 11, span = {1, 24, 25}, tokens = {6, 7}},
			{kind = .Value_Region, parent = 11, span = {1, 27, 66}, tokens = {9, 19}},
			{kind = .Expression_List, parent = 13, span = {1, 27, 66}, tokens = {9, 19}},
			{kind = .Procedure_Expression, parent = 14, span = {1, 27, 66}, tokens = {9, 19}},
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
		integer, _ := retained_typed_basic(artifact, .Int)
		testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
		procedure, _ := retained_proc_type(artifact, params, results, "contextless")
		callee, _ := artifact_symbol(artifact, "x", pkg, .Procedure, procedure, false, {1, 24, 25})
		testing.expect_value(t, retained_register_declaration(checker, file, {callee, 1, 11, 0}), Error.None)
		testing.expect_value(t, retained_register_resolved_entity(checker, callee, .Value), Error.None)
		files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, snapshot = snapshot, node = 11,
			description = target.windows_amd64(), scratch = context.allocator, declaration_files = files[:],
		}
		free, error := retained_deferred_free_call(input, {mode = .Value, type = procedure, symbol = callee})
		testing.expect_value(t, error, Error.None)
		testing.expect(t, !free)
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 15}, tokens = {0, 8}},
		{kind = .Or_Else_Expression, parent = 1, span = {1, 0, 15}, tokens = {0, 7}},
		{kind = .Call_Expression, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 4, 11}, tokens = {3, 4}},
		{kind = .Call_Expression, parent = 2, span = {1, 12, 15}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 7, span = {1, 12, 13}, tokens = {4, 5}},
		{kind = .Argument_List, parent = 7, span = {1, 13, 15}, tokens = {5, 7}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	declaration_text := "x::proc \"contextless\" () -> int {return 1}"
	declaration_snapshot, declaration_error := source.create_snapshot(2, "declaration", declaration_text, context.allocator)
	if !testing.expect_value(t, declaration_error, source.Error.None) {return}
	defer source.destroy_snapshot(&declaration_snapshot)
	declaration_tokens := [?]syntax.Token{
		{kind = .Identifier, span = {2, 0, 1}}, {kind = .Colon, span = {2, 1, 2}},
		{kind = .Colon, span = {2, 2, 3}}, {kind = .Kw_Proc, span = {2, 3, 7}},
		{kind = .String, span = {2, 8, 21}}, {kind = .Open_Paren, span = {2, 22, 23}},
		{kind = .Close_Paren, span = {2, 23, 24}}, {kind = .Arrow, span = {2, 25, 27}},
		{kind = .Identifier, span = {2, 28, 31}}, {kind = .Open_Brace, span = {2, 32, 33}},
		{kind = .Kw_Return, span = {2, 33, 39}}, {kind = .Integer, span = {2, 40, 41}},
		{kind = .Close_Brace, span = {2, 41, 42}}, {kind = .EOF, span = {2, 42, 42}},
	}
	declaration_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 42}, tokens = {0, 14}},
		{kind = .Value_Declaration, parent = 1, span = {2, 0, 42}, tokens = {0, 13}},
		{kind = .Name, parent = 2, span = {2, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {2, 3, 42}, tokens = {3, 13}},
		{kind = .Expression_List, parent = 4, span = {2, 3, 42}, tokens = {3, 13}},
		{kind = .Procedure_Expression, parent = 5, span = {2, 3, 42}, tokens = {3, 13}},
	}
	declaration_tree, declaration_tree_error := syntax.create_tree(declaration_snapshot, declaration_tokens[:], declaration_nodes[:], context.allocator)
	if !testing.expect_value(t, declaration_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&declaration_tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	params, _ := artifact_scope(artifact, pkg, .Block)
	results, _ := artifact_scope(artifact, pkg, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
	fallback_type, _ := retained_proc_type(artifact, params, results, "contextless")
	pair_params, _ := artifact_scope(artifact, pkg, .Block)
	pair_results, _ := artifact_scope(artifact, pkg, .Block)
	testing.expect_value(t, retained_proc_add(artifact, pair_params, pair_results, true, "", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, pair_params, pair_results, true, "", boolean, {}), Error.None)
	pair_type, _ := retained_proc_type(artifact, pair_params, pair_results, "contextless")
	data := (^Retained_Checker_Data)(checker)
	_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = pair_type})
	callee, _ := artifact_symbol(artifact, "x", pkg, .Procedure, fallback_type, false, {2, 0, 1})
	testing.expect_value(t, retained_register_resolved_entity(checker, callee, .Value), Error.None)
	files := [?]Retained_Declaration_File{{file = 2, scope = file, snapshot = declaration_snapshot, tree = declaration_tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = snapshot, node = 2,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	_, missing_error := check_retained_expression(input, &report)
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	testing.expect_value(t, retained_register_declaration(checker, file, {callee, 2, 2, 0}), Error.None)
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.type, integer)
	owner, _ := artifact_symbol(artifact, "owner", pkg, .Procedure, fallback_type, false, {})
	input.retention_owner = owner
	_, owner_error := check_retained_expression(input, &report)
	testing.expect_value(t, owner_error, Error.None)
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 1)
	dependency, dependency_error := retention_dependency_at(artifact, 0)
	testing.expect_value(t, dependency_error, Error.None)
	testing.expect_value(t, dependency.symbol, callee)
	block, _ := artifact_scope(artifact, file, .Block)
	local, _ := artifact_symbol(artifact, "x", block, .Variable, fallback_type, false, {})
	testing.expect_value(t, retained_register_lexical_operand(checker, local, .Value), Error.None)
	input.scope = block
	_, indirect_error := check_retained_expression(input, &report)
	testing.expect_value(t, indirect_error, Error.Uncovered_Construct)
	input.scope = file
	context_input := input
	context_input.conditional_call_tree, context_input.conditional_call_root = tree, 7
	context_input.node = 7
	inside, inside_error := retained_conditional_call(context_input)
	testing.expect_value(t, inside_error, Error.None)
	testing.expect(t, inside)
	context_input.node = 3
	outside, outside_error := retained_conditional_call(context_input)
	testing.expect_value(t, outside_error, Error.None)
	testing.expect(t, !outside)
	input.declaration_files = nil
	_, stale_error := check_retained_expression(input, &report)
	testing.expect_value(t, stale_error, Error.Uncovered_Construct)
}
