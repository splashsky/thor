package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_shared_prefix, m3fmt_shared_prefix_invalid and their wrapped forms.
@(test)
retained_shared_names_use_first_prefix :: proc(t: ^testing.T) {
	for valid in ([2]bool{true, false}) {
		text := "proc(#any_int x,#no_alias y:int)" if valid else "proc(#any_int x,#no_alias y:f32)"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}}, {kind = .Open_Paren, span = {1, 4, 5}},
			{kind = .Hash, span = {1, 5, 6}}, {kind = .Identifier, span = {1, 6, 13}},
			{kind = .Identifier, span = {1, 14, 15}}, {kind = .Comma, span = {1, 15, 16}},
			{kind = .Hash, span = {1, 16, 17}}, {kind = .Identifier, span = {1, 17, 25}},
			{kind = .Identifier, span = {1, 26, 27}}, {kind = .Colon, span = {1, 27, 28}},
			{kind = .Identifier, span = {1, 28, 31}}, {kind = .Close_Paren, span = {1, 31, 32}},
			{kind = .EOF, span = {1, 32, 32}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 32}, tokens = {0, 13}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, 32}, tokens = {0, 12}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 2, span = {1, 4, 32}, tokens = {1, 12}},
			{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 31}, tokens = {2, 11}},
			{kind = .Parameter_Prefix_List, parent = 5, span = {1, 5, 13}, tokens = {2, 4}},
			{kind = .Parameter_Prefix, parent = 6, span = {1, 5, 13}, tokens = {2, 4}},
			{kind = .Operator, parent = 7, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 7, span = {1, 6, 13}, tokens = {3, 4}},
			{kind = .Name_List, parent = 5, span = {1, 14, 27}, tokens = {4, 9}},
			{kind = .Name, parent = 10, span = {1, 14, 15}, tokens = {4, 5}},
			{kind = .Prefixed_Name, parent = 10, span = {1, 16, 27}, tokens = {6, 9}},
			{kind = .Parameter_Prefix_List, parent = 12, span = {1, 16, 25}, tokens = {6, 8}},
			{kind = .Parameter_Prefix, parent = 13, span = {1, 16, 25}, tokens = {6, 8}},
			{kind = .Operator, parent = 14, span = {1, 16, 17}, tokens = {6, 7}},
			{kind = .Name, parent = 14, span = {1, 17, 25}, tokens = {7, 8}},
			{kind = .Name, parent = 12, span = {1, 26, 27}, tokens = {8, 9}},
			{kind = .Operator, parent = 5, span = {1, 27, 28}, tokens = {9, 10}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 28, 31}, tokens = {10, 11}},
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
		scope, _ := artifact_scope(artifact, 0, .File)
		element, _ := retained_typed_basic(artifact, .Int if valid else .F32)
		_, _ = artifact_symbol(artifact, "int" if valid else "f32", scope, .Type_Name, element, false, {})
		messages: [2]diagnostic.Message
		text_storage: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_storage[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		if !valid {
			if testing.expect_value(t, sink.message_count, 2) {
				testing.expect_value(t, messages[0].primary, source.Span{1, 14, 15})
				testing.expect_value(t, messages[1].primary, source.Span{1, 26, 27})
			}
			continue
		}
		data := (^Artifact_Data)(artifact)
		for name in ([?]string{"x", "y"}) {
			symbol := scope_member(data, data.types[int(procedure) - 1].params, name, false)
			if !testing.expect(t, symbol != 0) {return}
			info, info_error := symbol_info(artifact, symbol)
			testing.expect_value(t, info_error, Error.None)
			testing.expect(t, info.any_int)
			testing.expect_value(t, info.type, element)
		}
	}
}
