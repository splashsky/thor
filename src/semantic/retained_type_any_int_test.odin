package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3decl_any_int_name_span and its wrapped form.
@(test)
retained_any_int_diagnostic_uses_parameter_name_span :: proc(t: ^testing.T) {
	text := "sample_value f32"
	snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 12}},
		{kind = .Identifier, span = {1, 13, 16}},
		{kind = .EOF, span = {1, 16, 16}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 3}},
		{kind = .Name, parent = 1, span = {1, 0, 12}, tokens = {0, 1}},
		{kind = .Parameter_Declaration, parent = 1, span = {1, 13, 16}, tokens = {1, 2}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	scope, _ := artifact_scope(artifact, 0, .File)
	float, _ := retained_typed_basic(artifact, .F32)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	testing.expect_value(t, retained_any_int_diagnostic(input, 2, float, {1, 0, 12}, &report), Error.None)
	testing.expect_value(t, retained_any_int_diagnostic(input, 3, float, {1, 13, 16}, &report), Error.None)
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 12})
		testing.expect_value(t, messages[1].primary, source.Span{1, 13, 14})
	}
}

@(test)
retained_any_int_parameter_type_and_identity :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	rune_type, _ := retained_typed_basic(artifact, .Rune)
	float, _ := retained_typed_basic(artifact, .F32)
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, members, integer, target.windows_amd64())
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	named, _ := artifact_distinct(artifact, enum_type)
	deep := integer
	for _ in 0..<65 {deep, _ = artifact_distinct(artifact, deep)}
	for example in ([?]struct {id: Type_ID, valid: bool}{
		{integer, true}, {rune_type, true}, {named, true}, {deep, true}, {float, false}, {untyped, false},
	}) {
		valid, error := is_any_int_parameter_type(artifact, example.id)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, valid, example.valid)
	}
	types: [2]Type_ID
	for &id, i in types {
		params, _ := artifact_scope(artifact, 0, .Block)
		results, _ := artifact_scope(artifact, 0, .Block)
		testing.expect_value(t, retained_proc_add(artifact, params, results, false, "x", integer, {}, i == 0), Error.None)
		id, _ = retained_proc_type(artifact, params, results, "")
	}
	equal, equal_error := types_equal(artifact, types[0], types[1])
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	data := (^Artifact_Data)(artifact)
	first := scope_member(data, data.types[int(types[0]) - 1].params, "x", false)
	second := scope_member(data, data.types[int(types[1]) - 1].params, "x", false)
	first_info, _ := symbol_info(artifact, first)
	second_info, _ := symbol_info(artifact, second)
	testing.expect(t, first_info.any_int)
	testing.expect(t, !second_info.any_int)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	count := len(data.symbols)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "bad", float, {}, true), Error.Invalid_Type)
	testing.expect_value(t, len(data.symbols), count)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "bad", integer, {}, true), Error.Invalid_Value)
}

@(test)
retained_any_int_parameter_resolves_syntax :: proc(t: ^testing.T) {
	for example in ([?]struct {text, name: string, valid: bool}{
		{"proc(#any_int x,y:int)", "int", true},
		{"proc(#any_int x,y:f32)", "f32", false},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input.odin", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Proc, span = {1, 0, 4}, origin = 0},
			{kind = .Open_Paren, span = {1, 4, 5}, origin = 1},
			{kind = .Hash, span = {1, 5, 6}, origin = 2},
			{kind = .Identifier, span = {1, 6, 13}, origin = 3},
			{kind = .Identifier, span = {1, 14, 15}, origin = 4},
			{kind = .Comma, span = {1, 15, 16}, origin = 5},
			{kind = .Identifier, span = {1, 16, 17}, origin = 6},
			{kind = .Colon, span = {1, 17, 18}, origin = 7},
			{kind = .Identifier, span = {1, 18, 21}, origin = 8},
			{kind = .Close_Paren, span = {1, 21, 22}, origin = 9},
			{kind = .EOF, span = {1, 22, 22}, origin = 10},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 22}, tokens = {0, 11}},
			{kind = .Procedure_Type, parent = 1, span = {1, 0, 22}, tokens = {0, 10}},
			{kind = .Operator, parent = 2, span = {1, 0, 4}, tokens = {0, 1}},
			{kind = .Parameter_List, parent = 2, span = {1, 4, 22}, tokens = {1, 10}},
			{kind = .Parameter_Declaration, parent = 4, span = {1, 5, 21}, tokens = {2, 9}},
			{kind = .Parameter_Prefix_List, parent = 5, span = {1, 5, 13}, tokens = {2, 4}},
			{kind = .Parameter_Prefix, parent = 6, span = {1, 5, 13}, tokens = {2, 4}},
			{kind = .Operator, parent = 7, span = {1, 5, 6}, tokens = {2, 3}},
			{kind = .Name, parent = 7, span = {1, 6, 13}, tokens = {3, 4}},
			{kind = .Name_List, parent = 5, span = {1, 14, 17}, tokens = {4, 7}},
			{kind = .Name, parent = 10, span = {1, 14, 15}, tokens = {4, 5}},
			{kind = .Name, parent = 10, span = {1, 16, 17}, tokens = {6, 7}},
			{kind = .Operator, parent = 5, span = {1, 17, 18}, tokens = {7, 8}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 18, 21}, tokens = {8, 9}},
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
		element, _ := retained_typed_basic(artifact, .Int if example.valid else .F32)
		_, _ = artifact_symbol(artifact, example.name, scope, .Type_Name, element, false, {})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		procedure, error := retained_resolve_type(input, &report)
		if !example.valid {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			messages: [2]diagnostic.Message
			text: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			procedure, error = retained_resolve_type(input, &report)
			if !testing.expect_value(t, error, Error.None) {return}
			testing.expect(t, procedure != 0)
			if testing.expect_value(t, sink.message_count, 2) {
				for message, i in messages {
					testing.expect_value(t, message.message, "A parameter with '#any_int' must be an integer, got f32")
					testing.expect_value(t, message.primary, source.Span{1, u64(14 + i * 2), u64(15 + i * 2)})
				}
			}
			short_messages: [1]diagnostic.Message
			short_text: [256]u8
			short_sink := Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
			input.diagnostics = &short_sink
			_, error = retained_resolve_type(input, &report)
			testing.expect_value(t, error, Error.Exhausted)
			testing.expect_value(t, short_sink.message_count, 1)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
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
