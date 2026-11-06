package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_optimization_policy_follows_trial_and_rollback :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .Package)
	owner, _ := artifact_symbol(artifact, "work", scope, .Procedure, 0, false, {})
	saved := retained_generic_checkpoint(checker)
	testing.expect_value(t, retained_record_optimization(checker, owner, .Favor_Size), Error.None)
	testing.expect_value(t, retained_record_optimization(checker, owner, .Favor_Size), Error.None)
	testing.expect_value(t, retained_record_optimization(checker, owner, .None), Error.Invalid_Value)
	testing.expect_value(t, retained_record_cold(checker, owner, .Enabled), Error.None)
	testing.expect_value(t, retained_record_cold(checker, owner, .Enabled), Error.None)
	testing.expect_value(t, retained_record_cold(checker, owner, .Disabled), Error.Invalid_Value)
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if testing.expect_value(t, trial_error, Error.None) {
		entries := (^Retained_Checker_Data)(trial).procedure_optimizations
		if testing.expect_value(t, len(entries), 1) {
			testing.expect_value(t, entries[0].symbol, owner)
			testing.expect_value(t, entries[0].mode, Retained_Procedure_Optimization_Mode.Favor_Size)
		}

		@(test)
		retained_cold_attribute_rejects_nonboolean_constant :: proc(t: ^testing.T) {
			text := "@(cold=1)f::proc(){}"
			snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .At, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
				{kind = .Identifier, span = {1, 2, 6}}, {kind = .Assign, span = {1, 6, 7}},
				{kind = .Integer, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
				{kind = .Identifier, span = {1, 9, 10}}, {kind = .Colon, span = {1, 10, 11}},
				{kind = .Colon, span = {1, 11, 12}}, {kind = .Kw_Proc, span = {1, 12, 16}},
				{kind = .Open_Paren, span = {1, 16, 17}}, {kind = .Close_Paren, span = {1, 17, 18}},
				{kind = .Open_Brace, span = {1, 18, 19}}, {kind = .Close_Brace, span = {1, 19, 20}},
				{kind = .EOF, span = {1, 20, 20}},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 20}, tokens = {0, 15}},
				{kind = .Attributed_Declaration, parent = 1, span = {1, 0, 20}, tokens = {0, 14}},
				{kind = .Attribute_List, parent = 2, span = {1, 0, 9}, tokens = {0, 6}},
				{kind = .Attribute_Group, parent = 3, span = {1, 0, 9}, tokens = {0, 6}},
				{kind = .Operator, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Attribute_Argument_List, parent = 4, span = {1, 1, 9}, tokens = {1, 6}},
				{kind = .Attribute_Entry, parent = 6, span = {1, 2, 8}, tokens = {2, 5}},
				{kind = .Name, parent = 7, span = {1, 2, 6}, tokens = {2, 3}},
				{kind = .Operator, parent = 7, span = {1, 6, 7}, tokens = {3, 4}},
				{kind = .Value_Region, parent = 7, span = {1, 7, 8}, tokens = {4, 5}},
				{kind = .Literal_Expression, parent = 10, span = {1, 7, 8}, tokens = {4, 5}},
				{kind = .Value_Declaration, parent = 2, span = {1, 9, 20}, tokens = {6, 14}},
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
			digits := [?]u8{1}
			number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
			messages: [2]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = file, node = 12, snapshot = snapshot,
				description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
				number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
			}
			cold := Retained_Cold_Policy.Unknown
			report: Uncovered_Report
			_, error := retained_procedure_attributes(input, 12, true, &report, cold = &cold)
			if !testing.expect_value(t, error, Error.None) || !testing.expect_value(t, sink.message_count, 1) {return}
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 8})
			testing.expect_value(t, messages[0].message, "Expected a boolean value for 'cold' or no value whatsoever")
			testing.expect_value(t, cold, Retained_Cold_Policy.Disabled)
			input.diagnostics = nil
			cold = .Unknown
			_, error = retained_procedure_attributes(input, 12, true, &report, cold = &cold)
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		cold := (^Retained_Checker_Data)(trial).procedure_cold
		if testing.expect_value(t, len(cold), 1) {
			testing.expect_value(t, cold[0].symbol, owner)
			testing.expect_value(t, cold[0].policy, Retained_Cold_Policy.Enabled)
		}
		destroy_retained_checker(&trial)
	}
	destroy_artifact(&fork)
	retained_generic_rollback(checker, saved)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_optimizations), 0)
	testing.expect_value(t, len((^Retained_Checker_Data)(checker).procedure_cold), 0)
}
