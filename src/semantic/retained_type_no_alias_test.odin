package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3decl_no_alias_nonpointer and its wrapped form.
@(test)
retained_no_alias_invalid_parameter_group_reports_once :: proc(t: ^testing.T) {
	text := "#no_alias first,second:int"
	snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 9}},
		{kind = .Identifier, span = {1, 10, 15}}, {kind = .Comma, span = {1, 15, 16}},
		{kind = .Identifier, span = {1, 16, 22}}, {kind = .Colon, span = {1, 22, 23}},
		{kind = .Identifier, span = {1, 23, 26}}, {kind = .EOF, span = {1, 26, 26}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 26}, tokens = {0, 8}},
		{kind = .Parameter_Declaration, parent = 1, span = {1, 0, 26}, tokens = {0, 7}},
		{kind = .Parameter_Prefix_List, parent = 2, span = {1, 0, 9}, tokens = {0, 2}},
		{kind = .Parameter_Prefix, parent = 3, span = {1, 0, 9}, tokens = {0, 2}},
		{kind = .Operator, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 4, span = {1, 1, 9}, tokens = {1, 2}},
		{kind = .Name_List, parent = 2, span = {1, 10, 22}, tokens = {2, 5}},
		{kind = .Name, parent = 7, span = {1, 10, 15}, tokens = {2, 3}},
		{kind = .Name, parent = 7, span = {1, 16, 22}, tokens = {4, 5}},
		{kind = .Operator, parent = 2, span = {1, 22, 23}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 23, 26}, tokens = {6, 7}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	file, _ := artifact_scope(artifact, 0, .File)
	params, _ := artifact_scope(artifact, file, .Block)
	results, _ := artifact_scope(artifact, file, .Block)
	integer, _ := retained_typed_basic(artifact, .Int)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	testing.expect_value(t, retained_proc_part_add(input, params, results, 2, false, integer, false, &report), Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	report = {}
	error := retained_proc_part_add(input, params, results, 2, false, integer, false, &report)
	if !testing.expect_value(t, error, Error.None) || !testing.expect_value(t, sink.message_count, 1) {return}
	testing.expect_value(t, messages[0].message, "'#no_alias' can only be applied to pointer-like type parameters")
	testing.expect_value(t, messages[0].primary, source.Span{1, 10, 15})
	for name in ([?]string{"first", "second"}) {
		symbol, lookup_error := lookup_name(artifact, params, name)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		info, info_error := symbol_info(artifact, symbol)
		testing.expect_value(t, info_error, Error.None)
		testing.expect(t, !info.no_alias)
	}
}
