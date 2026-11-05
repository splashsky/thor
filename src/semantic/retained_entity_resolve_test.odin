package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_thread_local_facts_follow_trial_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	variable, _ := artifact_symbol(artifact, "value", pkg, .Variable, 0, false, {})
	saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_thread_local(checker, variable, .Local_Exec), Error.None)
	testing.expect_value(t, retained_record_thread_local(checker, variable, .Local_Exec), Error.None)
	testing.expect_value(t, retained_record_thread_local(checker, variable, .Default), Error.Invalid_Value)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		entries := (^Retained_Checker_Data)(trial).thread_local_variables
		if testing.expect_value(t, len(entries), 1) {
			testing.expect_value(t, entries[0].model, Retained_Foreign_Thread_Local.Local_Exec)
		}
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).thread_local_variables), 0)
}

// Reference: m3runtime_procedure_alias and its wrapped form.
@(test)
retained_procedure_alias_keeps_original_identity_and_dependencies :: proc(t: ^testing.T) {
	text := "g::f;g"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
		{kind = .Semicolon, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
		{kind = .EOF, span = {1, 6, 6}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 5, 6}, tokens = {5, 6}},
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
	file, _ := artifact_scope(artifact, pkg, .File)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	integer, _ := retained_typed_basic(artifact, .Int)
	params, _ := artifact_scope(artifact, file, .Block)
	results, _ := artifact_scope(artifact, file, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
	signature, signature_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	callee, _ := artifact_symbol(artifact, "f", pkg, .Procedure, signature, false, {})
	alias, _ := artifact_symbol(artifact, "g", pkg, .Constant, 0, false, {1, 0, 1})
	owner, _ := artifact_symbol(artifact, "owner", pkg, .Constant, 0, false, {})
	testing.expect_value(t, retained_register_resolved_entity(checker, callee, .Value), Error.None)
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {alias, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 7, snapshot = snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:], retention_owner = owner,
	}
	report: Uncovered_Report
	testing.expect_value(t, retained_apply_require_results(input, signature, &report), Error.None)
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Value)
	testing.expect_value(t, value.symbol, callee)
	testing.expect_value(t, value.type, signature)
	testing.expect(t, retained_procedure_requires_results(checker, value.type))
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	if testing.expect_value(t, count, 2) {
		first, first_error := retention_dependency_at(artifact, 0)
		second, second_error := retention_dependency_at(artifact, 1)
		testing.expect_value(t, first_error, Error.None)
		testing.expect_value(t, second_error, Error.None)
		testing.expect_value(t, first.owner, alias)
		testing.expect_value(t, first.symbol, callee)
		testing.expect_value(t, second.owner, owner)
		testing.expect_value(t, second.symbol, alias)
	}
	other_params, _ := artifact_scope(artifact, file, .Block)
	other_results, _ := artifact_scope(artifact, file, .Block)
	other, _ := retained_proc_type(artifact, other_params, other_results, "contextless")
	testing.expect_value(t, artifact_assign_symbol_type(artifact, callee, other), Error.None)
	_, stale_error := check_retained_expression(input, &report)
	testing.expect_value(t, stale_error, Error.Invalid_Value)
}

// Reference: m3runtime_uninitialized_variable and its wrapped form.
@(test)
retained_uninitialized_variable_resolves_at_use_and_replays :: proc(t: ^testing.T) {
	text := "x:int;x"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Identifier, span = {1, 2, 5}}, {kind = .Semicolon, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .EOF, span = {1, 7, 7}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 7}, tokens = {0, 6}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 5}, tokens = {0, 3}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Type_Region, parent = 2, span = {1, 2, 5}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 6, 7}, tokens = {4, 5}},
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
	file, _ := artifact_scope(artifact, pkg, .File)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	symbol, _ := artifact_symbol(artifact, "x", pkg, .Variable, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_entity_declaration(checker, file, {symbol, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		description = description, scratch = context.allocator, declaration_files = files[:],
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Variable)
	testing.expect(t, value.writable_indirect)
	testing.expect_value(t, value.symbol, symbol)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{6, {1, 6, 7}})
	basic, basic_error := retained_basic_info(artifact, value.type)
	testing.expect_value(t, basic_error, Error.None)
	testing.expect_value(t, basic.typed, target.Basic_Kind.Int)
	replayed, replay_error := retained_resolve_entity(input, symbol, &report)
	testing.expect_value(t, replay_error, Error.None)
	testing.expect_value(t, replayed.type, value.type)
	testing.expect_value(t, replayed.mode, Addressing_Mode.Variable)
	testing.expect(t, replayed.writable_indirect)
}

// Reference: m3expr_entity_variable and m3expr_entity_variable_cycle.
@(test)
retained_package_variable_resolution_replays_and_detects_cycles :: proc(t: ^testing.T) {
	for cycle in ([?]bool{false, true}) {
		text := "x:=y;y:=x" if cycle else "x:=y;y:=true"
		end := u64(len(text))
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
			{kind = .Assign, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Semicolon, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
			{kind = .Colon, span = {1, 6, 7}}, {kind = .Assign, span = {1, 7, 8}},
			{kind = .Identifier, span = {1, 8, end}}, {kind = .EOF, span = {1, end, end}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 10}},
			{kind = .Value_Declaration, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Value_Region, parent = 2, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Expression_List, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Value_Declaration, parent = 1, span = {1, 5, end}, tokens = {5, 9}},
			{kind = .Name, parent = 7, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Value_Region, parent = 7, span = {1, 8, end}, tokens = {8, 9}},
			{kind = .Expression_List, parent = 9, span = {1, 8, end}, tokens = {8, 9}},
			{kind = .Identifier_Expression, parent = 10, span = {1, 8, end}, tokens = {8, 9}},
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
		file, _ := artifact_scope(artifact, pkg, .File)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		x, _ := artifact_symbol(artifact, "x", pkg, .Variable, 0, false, {1, 0, 1})
		y, _ := artifact_symbol(artifact, "y", pkg, .Variable, 0, false, {1, 5, 6})
		testing.expect_value(t, retained_register_entity_declaration(checker, file, {x, 1, 2, 0}), Error.None)
		testing.expect_value(t, retained_register_entity_declaration(checker, file, {y, 1, 7, 0}), Error.None)
		files := [?]Retained_Declaration_File{{file = 1, scope = file, tree = tree, snapshot = snapshot}}
		messages: [4]diagnostic.Message
		text_buffer: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 1, snapshot = snapshot,
			description = description, scratch = context.allocator, declaration_files = files[:], diagnostics = &sink,
		}
		report: Uncovered_Report
		value, error := retained_resolve_entity(input, x, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		if cycle {
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 2) {
				testing.expect_value(t, messages[0].message, "Illegal declaration cycle of `x`")
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
				testing.expect_value(t, messages[1].message, "\ty refers to")
				testing.expect_value(t, messages[1].primary, source.Span{1, 5, 5})
			}
			input.diagnostics = nil
			_, no_sink := retained_resolve_entity(input, x, &report)
			testing.expect_value(t, no_sink, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, value.mode, Addressing_Mode.Variable)
			testing.expect(t, value.writable_indirect)
			testing.expect_value(t, value.symbol, x)
			basic, basic_error := retained_basic_info(artifact, value.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.typed, target.Basic_Kind.Bool)
			input.node = 6
			other, expression_error := check_retained_expression(input, &report)
			testing.expect_value(t, expression_error, Error.None)
			testing.expect_value(t, other.mode, Addressing_Mode.Variable)
			testing.expect_value(t, other.symbol, y)
			testing.expect_value(t, other.provenance, syntax.Node_Ref{6, {1, 3, 4}})
			testing.expect_value(t, sink.message_count, 0)
			import_snapshot, import_source_error := source.create_snapshot(2, "use", "d.x;x", context.allocator)
			if !testing.expect_value(t, import_source_error, source.Error.None) {return}
			defer source.destroy_snapshot(&import_snapshot)
			import_tokens := [?]syntax.Token{
				{kind = .Identifier, span = {2, 0, 1}}, {kind = .Dot, span = {2, 1, 2}},
				{kind = .Identifier, span = {2, 2, 3}}, {kind = .Semicolon, span = {2, 3, 4}},
				{kind = .Identifier, span = {2, 4, 5}}, {kind = .EOF, span = {2, 5, 5}},
			}
			import_nodes := [?]syntax.Node{
				{kind = .File, span = {2, 0, 5}, tokens = {0, 6}},
				{kind = .Selector_Expression, parent = 1, span = {2, 0, 3}, tokens = {0, 3}},
				{kind = .Identifier_Expression, parent = 2, span = {2, 0, 1}, tokens = {0, 1}},
				{kind = .Operator, parent = 2, span = {2, 1, 2}, tokens = {1, 2}},
				{kind = .Name, parent = 2, span = {2, 2, 3}, tokens = {2, 3}},
				{kind = .Identifier_Expression, parent = 1, span = {2, 4, 5}, tokens = {4, 5}},
			}
			import_tree, import_tree_error := syntax.create_tree(import_snapshot, import_tokens[:], import_nodes[:], context.allocator)
			if !testing.expect_value(t, import_tree_error, syntax.Error.None) {return}
			defer syntax.destroy_tree(&import_tree)
			consumer, _ := artifact_scope(artifact, universe, .Package)
			consumer_file, _ := artifact_scope(artifact, consumer, .File)
			_, import_error := collect_retained_import(checker, consumer_file, pkg, "d", {2, 0, 1})
			if !testing.expect_value(t, import_error, Error.None) {return}
			import_input := input
			import_input.tree, import_input.snapshot, import_input.scope, import_input.node = import_tree, import_snapshot, consumer_file, 2
			qualified, qualified_error := check_retained_expression(import_input, &report)
			testing.expect_value(t, qualified_error, Error.None)
			testing.expect_value(t, qualified.mode, Addressing_Mode.Variable)
			testing.expect_value(t, qualified.symbol, x)
			testing.expect_value(t, qualified.provenance, syntax.Node_Ref{2, {2, 0, 3}})
			testing.expect_value(t, artifact_assign_symbol_kind(artifact, x, .Constant), Error.None)
			_, stale_error := retained_resolve_entity(input, x, &report)
			testing.expect_value(t, stale_error, Error.Invalid_Value)
			testing.expect_value(t, artifact_assign_symbol_kind(artifact, x, .Type_Name), Error.None)
			_, stale_error = check_retained_expression(import_input, &report)
			testing.expect_value(t, stale_error, Error.Invalid_Value)
			import_input.scope, import_input.node = file, 6
			_, stale_error = check_retained_expression(import_input, &report)
			testing.expect_value(t, stale_error, Error.Invalid_Value)
		}
	}
}
