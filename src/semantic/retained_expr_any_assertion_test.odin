package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_any_assertion and its wrapped form.
@(test)
retained_any_assertions_keep_type_and_runtime_dependencies :: proc(t: ^testing.T) {
	for example in ([?]struct {
		pointer, disabled, missing, no_rtti: bool,
		availability: Retained_Context_Availability,
		covered: bool,
	}{
		{availability = .Available, covered = true},
		{pointer = true, availability = .Unavailable, covered = true},
		{disabled = true, availability = .Unknown, covered = true},
		{missing = true, availability = .Available},
		{availability = .Unknown},
		{no_rtti = true, availability = .Available},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input", "x.(int)", context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Dot, span = {1, 1, 2}, origin = 1},
			{kind = .Open_Paren, span = {1, 2, 3}, origin = 2},
			{kind = .Identifier, span = {1, 3, 6}, origin = 3},
			{kind = .Close_Paren, span = {1, 6, 7}, origin = 4},
			{kind = .EOF, span = {1, 7, 7}, origin = 5},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 7}, tokens = {0, 6}},
			{kind = .Type_Assertion_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Type_Argument, parent = 2, span = {1, 2, 7}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 3, 6}, tokens = {3, 4}},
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
		scope, _ := artifact_scope(artifact, pkg, .Block)
		runtime, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		any_type, _ := retained_typed_basic(artifact, .Any)
		if example.pointer {any_type, _ = artifact_pointer(artifact, any_type)}
		x, _ := artifact_symbol(artifact, "x", scope, .Variable, any_type, false, {})
		if !testing.expect_value(t, retained_register_lexical_operand(checker, x, .Variable), Error.None) {return}
		params, _ := artifact_scope(artifact, pkg, .Block)
		results, _ := artifact_scope(artifact, pkg, .Block)
		procedure, _ := retained_proc_type(artifact, params, results, "contextless")
		owner, _ := artifact_symbol(artifact, "owner", pkg, .Procedure, procedure, false, {})
		helpers: [2]Symbol_ID
		if !example.missing && !example.disabled {
			names := [2]string{"type_assertion_check_with_context", "type_assertion_check2_with_context"}
			if example.availability == .Unavailable {
				names = {"type_assertion_check_contextless", "type_assertion_check2_contextless"}
			}
			for name, index in names {
				helpers[index], _ = artifact_symbol(artifact, name, runtime, .Procedure, procedure, false, {})
			}
		}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, retention_owner = owner,
			runtime_scope = runtime, context_availability = example.availability,
			checking_policy = {no_type_assert = example.disabled}, options = {no_rtti = example.no_rtti},
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !example.covered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Optional_Ok)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
		success, failure, split_error := retained_optional_split(checker, tree, value)
		testing.expect_value(t, split_error, Error.None)
		testing.expect_value(t, success, value.type)
		bool_info, bool_error := retained_basic_info(artifact, failure)
		if testing.expect_value(t, bool_error, Error.None) {
			testing.expect_value(t, bool_info.typed, target.Basic_Kind.Bool)
		}
		count, count_error := retention_dependency_count(artifact)
		if !testing.expect_value(t, count_error, Error.None) {continue}
		type_count, helper_count := 0, 0
		for index in 0..<count {
			dependency, dependency_error := retention_dependency_at(artifact, index)
			if !testing.expect_value(t, dependency_error, Error.None) {return}
			if dependency.reason == .Type_Info {
				type_count += 1
				testing.expect_value(t, dependency.type, value.type)
				testing.expect_value(t, dependency.owner, owner)
			} else if dependency.reason == .Runtime_Support {
				if !testing.expect(t, helper_count < len(helpers)) {return}
				testing.expect_value(t, dependency.symbol, helpers[helper_count])
				testing.expect_value(t, dependency.owner, owner)
				helper_count += 1
			}
		}
		testing.expect_value(t, type_count, 1)
		testing.expect_value(t, helper_count, 0 if example.disabled else 2)
	}
}
