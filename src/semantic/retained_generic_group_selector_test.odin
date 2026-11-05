package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "core:testing"

// Reference: m3generics_group_nested_selector and its wrapped form.
@(test)
retained_generic_group_rejects_selected_group_and_keeps_sibling :: proc(t: ^testing.T) {
	text := "proc{dep.inner, dep.two, local}"
	tokens := [?]syntax.Token{
		{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Brace, span = {1, 4, 5}},
		{kind = .Identifier, span = {1, 5, 8}}, {kind = .Dot, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 14}}, {kind = .Comma, span = {1, 14, 15}},
		{kind = .Identifier, span = {1, 16, 19}}, {kind = .Dot, span = {1, 19, 20}},
		{kind = .Identifier, span = {1, 20, 23}}, {kind = .Comma, span = {1, 23, 24}},
		{kind = .Identifier, span = {1, 25, 30}}, {kind = .Close_Brace, span = {1, 30, 31}},
		{kind = .EOF, span = {1, 31, 31}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 31}, {0, 13}}, {.Procedure_Group, 1, {1, 0, 31}, {0, 12}},
		{.Operator, 2, {1, 0, 4}, {0, 1}}, {.Selector_Expression, 2, {1, 5, 14}, {2, 5}},
		{.Identifier_Expression, 4, {1, 5, 8}, {2, 3}}, {.Operator, 4, {1, 8, 9}, {3, 4}},
		{.Name, 4, {1, 9, 14}, {4, 5}}, {.Selector_Expression, 2, {1, 16, 23}, {6, 9}},
		{.Identifier_Expression, 8, {1, 16, 19}, {6, 7}}, {.Operator, 8, {1, 19, 20}, {7, 8}},
		{.Name, 8, {1, 20, 23}, {8, 9}}, {.Identifier_Expression, 2, {1, 25, 30}, {10, 11}},
	}
	plain, ok := retained_generic_syntax_test_open(t, text, tokens[:], nodes[:])
	if !ok {return}
	defer retained_generic_syntax_test_close(&plain)
	wrapped, wrapped_ok := retained_generic_syntax_test_wrap(t, text, tokens[:], nodes[:])
	if !wrapped_ok {return}
	defer retained_generic_syntax_test_close(&wrapped)
	for fixture, index in ([?]Retained_Generic_Syntax_Test{plain, wrapped}) {
		file, _ := artifact_scope(fixture.artifact, fixture.scope, .File)
		dep, _ := artifact_scope(fixture.artifact, 0, .Package)
		dep_file, _ := artifact_scope(fixture.artifact, dep, .File)
		_, import_error := collect_retained_import(fixture.checker, file, dep, "dep", {1, 0, 1})
		testing.expect_value(t, import_error, Error.None)
		inner, _ := artifact_symbol(fixture.artifact, "inner", dep, .Constant, 0, false, {1, 0, 1})
		testing.expect_value(t, retained_register_declaration(fixture.checker, dep_file, {inner, 1, 1, 0}), Error.None)
		testing.expect_value(t, artifact_assign_symbol_kind(fixture.artifact, inner, .Procedure_Group), Error.None)
		checker := (^Retained_Checker_Data)(fixture.checker)
		checker.declarations[0].state = .Resolved
		checker.declarations[0].operand = {mode = .Procedure_Group, symbol = inner}
		integer, _ := retained_typed_basic(fixture.artifact, .Int)
		float, _ := retained_typed_basic(fixture.artifact, .F32)
		dep_parameters, _ := artifact_scope(fixture.artifact, dep_file, .Block)
		dep_results, _ := artifact_scope(fixture.artifact, dep_file, .Block)
		testing.expect_value(t, retained_proc_add(fixture.artifact, dep_parameters, dep_results, false, "x", float, {}), Error.None)
		dep_signature, _ := retained_proc_type(fixture.artifact, dep_parameters, dep_results, "contextless")
		dep_procedure, _ := artifact_symbol(fixture.artifact, "two", dep, .Procedure, dep_signature, false, {})
		testing.expect_value(t, retained_register_resolved_entity(fixture.checker, dep_procedure, .Value), Error.None)
		parameters, _ := artifact_scope(fixture.artifact, file, .Block)
		results, _ := artifact_scope(fixture.artifact, file, .Block)
		testing.expect_value(t, retained_proc_add(fixture.artifact, parameters, results, false, "x", integer, {}), Error.None)
		signature, _ := retained_proc_type(fixture.artifact, parameters, results, "contextless")
		local, _ := artifact_symbol(fixture.artifact, "local", fixture.scope, .Procedure, signature, false, {})
		testing.expect_value(t, retained_register_resolved_entity(fixture.checker, local, .Value), Error.None)
		outer, _ := artifact_symbol(fixture.artifact, "outer", fixture.scope, .Constant, 0, false, {})
		input := retained_generic_syntax_test_input(fixture)
		input.scope, input.node, input.retention_owner = file, syntax.Node_ID(2 + index), outer
		report: Uncovered_Report
		_, no_sink_error := retained_generic_group(input, &report)
		testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
		messages: [1]diagnostic.Message
		storage: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input.diagnostics = &sink
		report = {}
		value, error := retained_generic_group(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Procedure_Group)
		if testing.expect_value(t, sink.message_count, 1) {
			span := source.Span{1, 5 + u64(index), 14 + u64(index)}
			testing.expect_value(t, messages[0].primary, span)
			testing.expect_value(t, messages[0].message, "Expected a procedure entity")
		}
		members := (^Artifact_Data)(fixture.artifact).group_members
		if testing.expect_value(t, len(members), 2) {
			testing.expect_value(t, members[0].group, outer)
			testing.expect_value(t, members[0].member, dep_procedure)
			testing.expect_value(t, members[1].group, outer)
			testing.expect_value(t, members[1].member, local)
		}
	}
}
