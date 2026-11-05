package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_compound_default, m3fmt_compound_default_invalid and their wrapped forms.
@(test)
retained_compound_parameter_default_keeps_exact_value :: proc(t: ^testing.T) {
	for constant in ([2]bool{true, false}) {
		snapshot, source_error := source.create_snapshot(1, "input", "T{v}", context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Brace, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Close_Brace, span = {1, 3, 4}},
			{kind = .EOF, span = {1, 4, 4}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Element_List, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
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
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		members, _ := artifact_scope(artifact, scope, .Block)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, field_error := artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
		if !testing.expect_value(t, field_error, Error.None) {return}
		record, record_error := retained_struct_type(artifact, members)
		if !testing.expect_value(t, record_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		_, type_error := retained_universe_add(data, "T", .Type_Name, {mode = .Type, type = record})
		if !testing.expect_value(t, type_error, Error.None) {return}
		value := Retained_Operand{mode = .Variable, type = integer}
		kind := Symbol_Kind.Variable
		if constant {
			kind, value.mode = .Constant, .Constant
			value.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
		}
		_, value_error := retained_universe_add(data, "v", kind, value)
		if !testing.expect_value(t, value_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		result, is_nil, error := retained_checked_parameter_default(input, 0, &report)
		if !constant {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect(t, !is_nil)
		testing.expect_value(t, result.type, record)
		parameters, _ := artifact_scope(artifact, scope, .Block)
		symbol, symbol_error := artifact_symbol(artifact, "p", parameters, .Variable, record, false, {})
		if !testing.expect_value(t, symbol_error, Error.None) {return}
		checkpoint := retained_generic_checkpoint(checker)
		if !testing.expect_value(t, retained_record_parameter_default(input, symbol, result, false, &report), Error.None) {return}
		present, proven, proof_error := retained_proven_parameter_default(input, symbol)
		testing.expect_value(t, proof_error, Error.None)
		testing.expect(t, present && proven)
		testing.expect_value(t, data.parameter_defaults[0].compound, result.exact)
		fork, fork_error := fork_artifact(artifact, context.allocator)
		if !testing.expect_value(t, fork_error, Error.None) {return}
		defer destroy_artifact(&fork)
		trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
		if !testing.expect_value(t, trial_error, Error.None) {return}
		defer destroy_retained_checker(&trial)
		retained_generic_rollback(checker, checkpoint)
		present, proven, proof_error = retained_proven_parameter_default(input, symbol)
		testing.expect_value(t, proof_error, Error.None)
		testing.expect(t, !present && !proven)
		input.checker = trial
		present, proven, proof_error = retained_proven_parameter_default(input, symbol)
		testing.expect_value(t, proof_error, Error.None)
		testing.expect(t, present && proven)
		trial_data := (^Retained_Checker_Data)(trial)
		stored := trial_data.values[int(trial_data.parameter_defaults[0].compound) - 1]
		testing.expect_value(t, stored.value.kind, Exact_Kind.Compound)
		if testing.expect_value(t, len(stored.compound_elements), 1) {
			testing.expect_value(t, trial_data.values[int(stored.compound_elements[0]) - 1].value.components[0].text, "1")
		}
	}
}

// Reference: m3fmt_compound_default and its wrapped form.
@(test)
retained_result_defaults_are_checked_and_recorded :: proc(t: ^testing.T) {
	text := "proc() -> (n:=1)"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
		{kind = .Close_Paren, span = {1, 5, 6}}, {kind = .Arrow, span = {1, 7, 9}},
		{kind = .Open_Paren, span = {1, 10, 11}}, {kind = .Identifier, span = {1, 11, 12}},
		{kind = .Colon, span = {1, 12, 13}}, {kind = .Assign, span = {1, 13, 14}},
		{kind = .Integer, span = {1, 14, 15}}, {kind = .Close_Paren, span = {1, 15, 16}},
		{kind = .EOF, span = {1, 16, 16}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 11}},
		{kind = .Procedure_Type, parent = 1, span = {1, 0, 16}, tokens = {0, 10}},
		{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
		{kind = .Parameter_List, parent = 2, span = {1, 4, 6}, tokens = {1, 3}},
		{kind = .Operator, parent = 2, span = {1, 7, 9}, tokens = {3, 4}},
		{kind = .Result_List, parent = 2, span = {1, 10, 16}, tokens = {4, 10}},
		{kind = .Parameter_Declaration, parent = 6, span = {1, 11, 15}, tokens = {5, 9}},
		{kind = .Name_List, parent = 7, span = {1, 11, 12}, tokens = {5, 6}},
		{kind = .Name, parent = 8, span = {1, 11, 12}, tokens = {5, 6}},
		{kind = .Operator, parent = 7, span = {1, 12, 13}, tokens = {6, 7}},
		{kind = .Operator, parent = 7, span = {1, 13, 14}, tokens = {7, 8}},
		{kind = .Literal_Expression, parent = 7, span = {1, 14, 15}, tokens = {8, 9}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	procedure, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, procedure)
	if !testing.expect_value(t, info_error, Error.None) {return}
	symbol, lookup_error := lookup_name(artifact, info.results, "n")
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	present, proven, proof_error := retained_proven_parameter_default(input, symbol)
	testing.expect_value(t, proof_error, Error.None)
	testing.expect(t, present && proven)
	value, is_nil, found, value_error := parameter_default_value(artifact, symbol)
	testing.expect_value(t, value_error, Error.None)
	testing.expect(t, found && !is_nil)
	text_value, text_error := constant_text(artifact, value)
	testing.expect_value(t, text_error, Error.None)
	testing.expect_value(t, text_value, "1")
}
