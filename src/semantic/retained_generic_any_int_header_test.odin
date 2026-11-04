package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3generics_any_int_polymorphic_header and its wrapped form.
@(test)
retained_generic_header_rejects_any_int_type_parameter :: proc(t: ^testing.T) {
	text := "f::proc(#any_int x:$T){}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Colon, span = {1, 1, 2}},
		{kind = .Colon, span = {1, 2, 3}}, {kind = .Kw_Proc, span = {1, 3, 7}},
		{kind = .Open_Paren, span = {1, 7, 8}}, {kind = .Hash, span = {1, 8, 9}},
		{kind = .Identifier, span = {1, 9, 16}}, {kind = .Identifier, span = {1, 17, 18}},
		{kind = .Colon, span = {1, 18, 19}}, {kind = .Dollar, span = {1, 19, 20}},
		{kind = .Identifier, span = {1, 20, 21}}, {kind = .Close_Paren, span = {1, 21, 22}},
		{kind = .Open_Brace, span = {1, 22, 23}}, {kind = .Close_Brace, span = {1, 23, 24}},
		{kind = .EOF, span = {1, 24, 24}},
	}
	nodes := [?]syntax.Node{
		{.File, 0, {1, 0, 24}, {0, 15}}, {.Value_Declaration, 1, {1, 0, 24}, {0, 14}},
		{.Name, 2, {1, 0, 1}, {0, 1}}, {.Value_Region, 2, {1, 3, 24}, {3, 14}},
		{.Expression_List, 4, {1, 3, 24}, {3, 14}}, {.Procedure_Expression, 5, {1, 3, 24}, {3, 14}},
		{.Procedure_Type, 6, {1, 3, 22}, {3, 12}}, {.Operator, 7, {1, 3, 7}, {3, 4}},
		{.Parameter_List, 7, {1, 7, 22}, {4, 12}}, {.Parameter_Declaration, 9, {1, 8, 21}, {5, 11}},
		{.Parameter_Prefix_List, 10, {1, 8, 16}, {5, 7}}, {.Parameter_Prefix, 11, {1, 8, 16}, {5, 7}},
		{.Operator, 12, {1, 8, 9}, {5, 6}}, {.Name, 12, {1, 9, 16}, {6, 7}},
		{.Name_List, 10, {1, 17, 18}, {7, 8}}, {.Name, 15, {1, 17, 18}, {7, 8}},
		{.Operator, 10, {1, 18, 19}, {8, 9}}, {.Polymorphic_Type, 10, {1, 19, 21}, {9, 11}},
		{.Operator, 18, {1, 19, 20}, {9, 10}}, {.Name, 18, {1, 20, 21}, {10, 11}},
		{.Region, 6, {1, 22, 24}, {12, 14}}, {.Block_Statement, 21, {1, 22, 24}, {12, 14}},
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
	owner, _ := artifact_symbol(artifact, "f", pkg, .Procedure, 0, false, {1, 0, 1})
	testing.expect_value(t, retained_register_declaration(checker, file, {owner, 1, 2, 0}), Error.None)
	files := [?]Retained_Declaration_File{{file = 1, scope = file, snapshot = snapshot, tree = tree}}
	messages: [1]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		retention_owner = owner, declaration_files = files[:], description = target.windows_amd64(),
		scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	reported, error := retained_check_generic_header(input, owner, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, reported)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 17, 18})
		testing.expect_value(t, messages[0].message, "A parameter with '#any_int' must be an integer, got $T")
	}
	input.diagnostics = nil
	reported, error = retained_check_generic_header(input, owner, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect(t, !reported)
}
