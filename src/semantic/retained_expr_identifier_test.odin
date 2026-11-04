package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_blank_value.
@(test)
retained_blank_value_matches_reference :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "_", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .EOF, span = {1, 1, 1}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 1}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 1}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, scope_error := artifact_scope(artifact, 0, .Package)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	messages: [1]diagnostic.Message
	text: [64]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, diagnostics = &sink, scratch = context.allocator}
	report: Uncovered_Report
	operand, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, operand.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'_' cannot be used as a value")
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 1})
	}
	input.diagnostics = nil
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

@(test)
retained_identifier_fails_closed_for_unverified_package_scope :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "bool", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, 4}},
		{kind = .EOF, span = {1, 4, 4}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 1}},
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
	procedure, _ := artifact_scope(artifact, file, .Procedure)
	block, _ := artifact_scope(artifact, procedure, .Block)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = block, node = 2, snapshot = snapshot,
		scratch = context.allocator, unverified_package_scope = true,
	}
	report: Uncovered_Report
	_, expression_error := check_retained_expression(input, &report)
	testing.expect_value(t, expression_error, Error.Uncovered_Construct)
	_, type_error := retained_resolve_type(input, &report)
	testing.expect_value(t, type_error, Error.Uncovered_Construct)
	input.unverified_package_scope = false
	value, verified_error := check_retained_expression(input, &report)
	testing.expect_value(t, verified_error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Type)
	input.unverified_package_scope = true
	local_type, _ := retained_typed_basic(artifact, .Bool)
	local, local_error := artifact_symbol(artifact, "bool", procedure, .Variable, local_type, false, {1, 0, 4})
	if !testing.expect_value(t, local_error, Error.None) {return}
	if !testing.expect_value(t, retained_register_lexical_operand(checker, local, .Variable), Error.None) {return}
	local_lookup_error: Error
	value, local_lookup_error = check_retained_expression(input, &report)
	testing.expect_value(t, local_lookup_error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Variable)
	testing.expect_value(t, value.symbol, local)
}

@(test)
retained_parenthesized_type_name_preserves_identity :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "((T))", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [6]syntax.Token{
		{kind = .Open_Paren, span = {1, 0, 1}},
		{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Close_Paren, span = {1, 3, 4}, origin = 3},
		{kind = .Close_Paren, span = {1, 4, 5}, origin = 4},
		{kind = .EOF, span = {1, 5, 5}, origin = 5},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
		{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 3, span = {1, 2, 3}, tokens = {2, 3}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .Package)
	integer, _ := artifact_integer(artifact, true, 32)
	symbol, _ := artifact_symbol(artifact, "T", scope, .Type_Name, integer, false, {1, 2, 3})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot, scratch = context.allocator}
	report: Uncovered_Report
	operand, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, operand.mode, Addressing_Mode.Type)
	testing.expect_value(t, operand.type, integer)
	testing.expect_value(t, operand.symbol, symbol)
	testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, {1, 0, 5}})
	testing.expect_value(t, report.node_total, u64(0))
}

// Reference: m3decl_universe.
@(test)
retained_identifier_resolves_universe_entities :: proc(t: ^testing.T) {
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
	for example in ([?]struct {name: string, mode: Addressing_Mode, builtin: Builtin_ID}{
		{"true", .Constant, 0}, {"false", .Constant, 0},
		{"nil", .Value, 0}, {"int", .Type, 0}, {"len", .Builtin, Builtin_ID(Builtin_Kind.Len)},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.name, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		end := u64(len(example.name))
		tokens := [2]syntax.Token{
			{kind = .Identifier, span = {1, 0, end}},
			{kind = .EOF, span = {1, end, end}, origin = 1},
		}

		// Reference: m3expr_import_value.
		@(test)
		retained_identifier_rejects_bare_import :: proc(t: ^testing.T) {
			snapshot, snapshot_error := source.create_snapshot(1, "input", "fmt", context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [2]syntax.Token{
				{kind = .Identifier, span = {1, 0, 3}},
				{kind = .EOF, span = {1, 3, 3}, origin = 1},
			}
			nodes := [2]syntax.Node{
				{kind = .File, span = {1, 0, 3}, tokens = {0, 2}},
				{kind = .Identifier_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 1}},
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
			target_scope, _ := artifact_scope(artifact, 0, .Package)
			_, import_error := collect_retained_import(checker, file, target_scope, "fmt", {1, 0, 3})
			if !testing.expect_value(t, import_error, Error.None) {return}
			messages: [1]diagnostic.Message
			text: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
				diagnostics = &sink, scratch = context.allocator,
			}
			report: Uncovered_Report
			value, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 3}})
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Use of import name 'fmt' not in the form of 'x.y'")
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 3})
			}
			input.diagnostics = nil
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.Uncovered_Construct)
			input.diagnostics = &sink
			unregistered_scope, _ := artifact_scope(artifact, pkg, .File)
			_, _ = artifact_symbol(artifact, "fmt", unregistered_scope, .Import_Name, 0, false, {1, 0, 3})
			input.scope = unregistered_scope
			_, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.Uncovered_Construct)
			block, _ := artifact_scope(artifact, file, .Block)
			integer, _ := artifact_integer(artifact, true, 32)
			local, _ := artifact_symbol(artifact, "fmt", block, .Variable, integer, false, {1, 0, 3})
			testing.expect_value(t, retained_register_lexical_operand(checker, local, .Variable), Error.None)
			input.scope = block
			value, error = check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Variable)
			testing.expect_value(t, value.symbol, local)
			testing.expect_value(t, sink.message_count, 1)
		}
		nodes := [2]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 2}},
			{kind = .Identifier_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 1}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, example.mode)
		testing.expect_value(t, value.builtin, example.builtin)
		symbol, symbol_error := lookup_name(artifact, file, example.name)
		testing.expect_value(t, symbol_error, Error.None)
		testing.expect_value(t, value.symbol, symbol)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, end}})
		if example.mode == .Constant {testing.expect(t, value.exact != 0)}
		if example.mode == .Type || example.mode == .Constant || example.mode == .Value {testing.expect(t, value.type != 0)}
	}
}
