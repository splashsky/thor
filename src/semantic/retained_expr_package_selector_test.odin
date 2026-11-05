package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_builtin_package and its wrapped form.
@(test)
retained_builtin_package_exports_known_builtin_identities :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	testing.expect_value(t, retained_initialize_builtin_package(checker, pkg), Error.None)
	for entry in RETAINED_UNIVERSE_BUILTINS {
		symbol, exported, lookup_error := lookup_package_member(artifact, pkg, entry.name)
		if !testing.expect(t, lookup_error == .None && exported) {continue}
		value, value_error := retained_universe_operand(checker, symbol)
		testing.expect_value(t, value_error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Builtin)
		testing.expect_value(t, value.builtin, Builtin_ID(entry.kind))
		testing.expect_value(t, value.symbol, symbol)
	}
	_, _, missing_error := lookup_package_member(artifact, pkg, "No_Such_Name")
	testing.expect_value(t, missing_error, Error.Unresolved)
	abs, _, _ := lookup_package_member(artifact, pkg, "abs")
	value, value_error := retained_builtin_package_operand(checker, abs)
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value.builtin, Builtin_ID(Builtin_Kind.Abs))
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if !testing.expect_value(t, trial_error, Error.None) {return}
	defer destroy_retained_checker(&trial)
	value, value_error = retained_builtin_package_operand(trial, abs)
	testing.expect_value(t, value_error, Error.None)
	testing.expect_value(t, value.builtin, Builtin_ID(Builtin_Kind.Abs))
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, abs, .Constant), Error.None)
	_, changed_error := retained_builtin_package_operand(checker, abs)
	testing.expect_value(t, changed_error, Error.Invalid_Value)
}

// Reference: m3expr_import_missing_member, m3expr_import_member_suggestion
// and m3expr_import_private_member.
@(test)
retained_missing_imported_package_member :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", "d.Unknown d.hidden", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 9}, origin = 2}, {kind = .Identifier, span = {1, 10, 11}, origin = 3},
		{kind = .Dot, span = {1, 11, 12}, origin = 4}, {kind = .Identifier, span = {1, 12, 18}, origin = 5},
		{kind = .EOF, span = {1, 18, 18}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 7}},
		{kind = .Selector_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Operator, parent = 2, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Name, parent = 2, span = {1, 2, 9}, tokens = {2, 3}},
		{kind = .Selector_Expression, parent = 1, span = {1, 10, 18}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 10, 11}, tokens = {3, 4}},
		{kind = .Operator, parent = 6, span = {1, 11, 12}, tokens = {4, 5}},
		{kind = .Name, parent = 6, span = {1, 12, 18}, tokens = {5, 6}},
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
	target_pkg, _ := artifact_scope(artifact, 0, .Package)
	target_file, _ := artifact_scope(artifact, target_pkg, .File)
	contexts := [?]Retained_Declaration_File{{file = 1, scope = target_file, tree = tree, snapshot = snapshot}}
	_, _ = artifact_symbol(artifact, "Present", target_pkg, .Constant, 0, false, {})
	_, _ = artifact_symbol(artifact, "hidden", target_pkg, .Constant, 0, true, {})
	_, import_error := collect_retained_import(checker, file, target_pkg, "d", {1, 0, 1})
	if !testing.expect_value(t, import_error, Error.None) {return}
	messages: [1]diagnostic.Message
	notes: [2]string
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, snapshot = snapshot,
		node = 2, scratch = context.allocator, diagnostics = &sink, declaration_files = contexts[:],
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	testing.expect_value(t, value.provenance, syntax.Node_Ref{2, {1, 0, 9}})
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].code, "SEM011")
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 9})
		testing.expect_value(t, messages[0].message, "'Unknown' is not declared by 'd'")
		testing.expect_value(t, len(messages[0].notes), 0)
	}
	input.diagnostics = nil
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	input.diagnostics = &sink
	sink.message_count, sink.text_count = 0, 0
	input.node = 6
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 10, 18})
		testing.expect_value(t, messages[0].message, "'hidden' is not exported by 'd'")
		testing.expect_value(t, len(messages[0].notes), 0)
	}
	input.node = 2
	sink.message_count, sink.text_count = 0, 0
	input.conditional_lookup_guard = true
	node, _ := syntax.node(tree, input.node)
	_, error = retained_package_selector_error(input, &report, node, target_pkg, "d", "Unknown", false)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	input.conditional_lookup_guard = false
	other, _ := artifact_scope(artifact, 0, .Package)
	testing.expect_value(t, artifact_using(artifact, target_pkg, other, 0, {}), Error.None)
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	// A separate complete package without using edges permits direct suggestions.
	target_pkg, _ = artifact_scope(artifact, 0, .Package)
	target_file, _ = artifact_scope(artifact, target_pkg, .File)
	contexts[0].scope = target_file
	other_file, _ := artifact_scope(artifact, pkg, .File)
	_, import_error = collect_retained_import(checker, other_file, target_pkg, "d", {1, 0, 1})
	if !testing.expect_value(t, import_error, Error.None) {return}
	input.scope = other_file
	_, _ = artifact_symbol(artifact, "Unknow", target_pkg, .Constant, 0, false, {})
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 9})
		testing.expect_value(t, messages[0].message, "'Unknown' is not declared by 'd'")
		if testing.expect_value(t, len(messages[0].notes), 2) {
			testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean?")
			testing.expect_value(t, messages[0].notes[1], "\t\tUnknow")
		}
	}
	sink.message_count, sink.text_count, sink.note_count = 0, 0, 0
	_, _ = artifact_symbol(artifact, "Unknowns", target_pkg, .Constant, 0, true, {})
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None)
	builtin, _ := artifact_scope(artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_builtin_package(checker, builtin), Error.None)
	intrinsics, _ := artifact_scope(artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.None)
	for virtual in ([?]Scope_ID{builtin, intrinsics}) {
		_, error = retained_package_selector_error(input, &report, node, virtual, "d", "Unknown", false)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}
