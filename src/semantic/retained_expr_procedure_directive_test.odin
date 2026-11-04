package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_procedure_directive_normal, m3expr_procedure_directive_none.
@(test)
retained_procedure_directive_uses_authenticated_body :: proc(t: ^testing.T) {
	text := "f::proc(){#procedure}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Close_Paren, span = {1, 8, 9}},
		{kind = .Open_Brace, span = {1, 9, 10}}, {kind = .Hash, span = {1, 10, 11}},
		{kind = .Identifier, span = {1, 11, 20}}, {kind = .Close_Brace, span = {1, 20, 21}},
		{kind = .EOF, span = {1, 21, 21}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 21}, tokens = {0, 11}},
		{kind = .Value_Declaration, parent = 1, span = {1, 0, 21}, tokens = {0, 10}},
		{kind = .Name, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Value_Region, parent = 2, span = {1, 3, 21}, tokens = {3, 10}},
		{kind = .Expression_List, parent = 4, span = {1, 3, 21}, tokens = {3, 10}},
		{kind = .Procedure_Expression, parent = 5, span = {1, 3, 21}, tokens = {3, 10}},
		{kind = .Procedure_Type, parent = 6, span = {1, 3, 9}, tokens = {3, 6}},
		{kind = .Operator, parent = 7, span = {1, 3, 7}, tokens = {3, 4}},
		{kind = .Parameter_List, parent = 7, span = {1, 7, 9}, tokens = {4, 6}},
		{kind = .Region, parent = 6, span = {1, 9, 21}, tokens = {6, 10}},
		{kind = .Block_Statement, parent = 10, span = {1, 9, 21}, tokens = {6, 10}},
		{kind = .Basic_Directive, parent = 11, span = {1, 10, 20}, tokens = {7, 9}},
		{kind = .Operator, parent = 12, span = {1, 10, 11}, tokens = {7, 8}},
		{kind = .Name, parent = 12, span = {1, 11, 20}, tokens = {8, 9}},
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
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	if !testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None) {return}
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 6, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	prepared, expression_ref, body_ref, prepare_error := retained_prepare_entity_procedure(input, owner, &report)
	if !testing.expect_value(t, prepare_error, Error.None) {return}
	info, info_error := type_info(artifact, prepared)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Proc)
	testing.expect_value(t, expression_ref, syntax.Node_Ref{6, {1, 3, 21}})
	testing.expect_value(t, body_ref, syntax.Node_Ref{11, {1, 9, 21}})
	missing := input
	missing.declaration_files = nil
	_, _, _, missing_error := retained_prepare_entity_procedure(missing, owner, &report)
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
	procedure_scope, _ := artifact_scope(artifact, file, .Procedure)
	body_scope, _ := artifact_scope(artifact, procedure_scope, .Block)
	signature, body, register_error := retained_register_procedure_body_scope(input, body_scope, &report)
	if !testing.expect_value(t, register_error, Error.None) {return}
	testing.expect_value(t, body, syntax.Node_ID(11))
	input.node, input.scope, input.enclosing_procedure = 12, body_scope, signature
	for example in ([?]struct {policy: Retained_Source_Location_Policy, want: string}{
		{.Normal, "f"}, {.Filename, "f"}, {.None, ""},
	}) {
		input.source_location_policy = example.policy
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{12, {1, 10, 20}})
		basic, basic_error := retained_basic_info(artifact, value.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.String)
		testing.expect_value(t, (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value.string_value, example.want)
	}
	input.source_location_policy = .Unknown
	_, unknown_error := check_retained_expression(input, &report)
	testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
	input.source_location_policy = .Normal
	input.retention_owner = 0
	_, forged_error := check_retained_expression(input, &report)
	testing.expect_value(t, forged_error, Error.Uncovered_Construct)
	input.scope, input.enclosing_procedure = file, 0
	_, nested_error := check_retained_expression(input, &report)
	testing.expect_value(t, nested_error, Error.Uncovered_Construct)
}

// Reference: m3expr_procedure_directive_global.
@(test)
retained_procedure_directive_reports_global_context :: proc(t: ^testing.T) {
	text := "#procedure"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 10}},
		{kind = .EOF, span = {1, 10, 10}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 3}},
		{kind = .Basic_Directive, parent = 1, span = {1, 0, 10}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 10}, tokens = {1, 2}},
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
	scope, _ := artifact_scope(artifact, 0, .Package)
	messages: [1]diagnostic.Message
	text_buffer: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		diagnostics = &sink, scratch = context.allocator,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "#procedure may only be used within procedures")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 1})
	}
}
