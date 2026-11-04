package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_type_switch_reports_checked_generic_variants :: proc(t: ^testing.T) {
	for example in ([?]struct {complete, pointer, alias: bool, spelling: string}{
		{true, false, false, "Box($T=int)"},
		{true, false, true, "Box($T=int)"},
		{true, true, false, "^Box($T=int)"},
		{false, false, false, ""},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", "switch Box(int)", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Switch, span = {1, 0, 6}},
			{kind = .Identifier, span = {1, 7, 10}, origin = 1},
			{kind = .Open_Paren, span = {1, 10, 11}, origin = 2},
			{kind = .Identifier, span = {1, 11, 14}, origin = 3},
			{kind = .Close_Paren, span = {1, 14, 15}, origin = 4},
			{kind = .EOF, span = {1, 15, 15}, origin = 5},
		}

		@(test)
		retained_type_switch_unknown_builtin_call_uses_expression_span :: proc(t: ^testing.T) {
			snapshot, snapshot_error := source.create_snapshot(1, "input", "switch type_of(x)", context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .Kw_Switch, span = {1, 0, 6}},
				{kind = .Identifier, span = {1, 7, 14}, origin = 1},
				{kind = .Open_Paren, span = {1, 14, 15}, origin = 2},
				{kind = .Identifier, span = {1, 15, 16}, origin = 3},
				{kind = .Close_Paren, span = {1, 16, 17}, origin = 4},
				{kind = .EOF, span = {1, 17, 17}, origin = 5},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 17}, tokens = {0, 6}},
				{kind = .Type_Switch_Statement, parent = 1, span = {1, 0, 17}, tokens = {0, 5}},
				{kind = .Call_Expression, parent = 2, span = {1, 7, 17}, tokens = {1, 5}},
				{kind = .Identifier_Expression, parent = 3, span = {1, 7, 14}, tokens = {1, 2}},
				{kind = .Argument_List, parent = 3, span = {1, 14, 17}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 15, 16}, tokens = {3, 4}},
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
			integer, integer_error := retained_typed_basic(artifact, .Int)
			if !testing.expect_value(t, integer_error, Error.None) {return}
			messages: [1]diagnostic.Message
			buffer: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = buffer[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
				description = target.windows_amd64(), diagnostics = &sink, scratch = context.allocator,
			}
			report: Uncovered_Report
			testing.expect_value(t, retained_type_switch_unknown(input, &report, 3, integer), Error.None)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Unknown variant type, got 'int'")
				testing.expect_value(t, messages[0].primary, nodes[2].span)
			}
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 15}, tokens = {0, 6}},
			{kind = .Type_Switch_Statement, parent = 1, span = {1, 0, 15}, tokens = {0, 5}},
			{kind = .Call_Expression, parent = 2, span = {1, 7, 15}, tokens = {1, 5}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 7, 10}, tokens = {1, 2}},
			{kind = .Argument_List, parent = 3, span = {1, 10, 15}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 11, 14}, tokens = {3, 4}},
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
		members, _ := artifact_scope(artifact, scope, .Block)
		base, _ := retained_struct_type(artifact, members)
		integer, _ := retained_typed_basic(artifact, .Int)
		owner, _ := artifact_symbol(artifact, "Box", scope, .Constant, 0, false, {})
		checker_data := (^Retained_Checker_Data)(checker)
		checker_data.declarations = make([dynamic]Retained_Declaration, 0, 1, context.allocator)
		append(&checker_data.declarations, Retained_Declaration{
			collected = {symbol = owner}, state = .Resolved,
			operand = {mode = .Generic_Record, generic_record_owner = owner},
		})
		args := [?]Retained_Operand{{mode = .Type, type = integer}}
		instance, _, instance_error := retained_generic_instance_reserve(checker, owner, args[:], context.allocator)
		if !testing.expect_value(t, instance_error, Error.None) {return}
		names := [?]Retained_Generic_Record_Parameter{{name = "T"}}
		if !testing.expect_value(t, retained_generic_instance_names(checker, instance, names[:]), Error.None) {return}
		if example.complete {
			if !testing.expect_value(t, retained_generic_instance_complete(artifact, instance, base), Error.None) {return}
		}
		if example.alias {instance, instance_error = artifact_alias(artifact, instance)}
		if example.pointer {instance, instance_error = artifact_pointer(artifact, instance)}
		if !testing.expect_value(t, instance_error, Error.None) {return}
		messages: [2]diagnostic.Message
		notes: [2]string
		buffer: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), diagnostics = &sink, scratch = context.allocator,
		}
		variants := [?]Retained_Type_Switch_Variant{{type = instance}}
		report: Uncovered_Report
		got := retained_type_switch_missing(input, &report, variants[:], 1)
		if !example.complete {
			testing.expect_value(t, got, Error.Uncovered_Construct)
			testing.expect_value(t, sink.message_count, 0)
			continue
		}
		if !testing.expect_value(t, got, Error.None) || !testing.expect_value(t, sink.message_count, 1) {return}
		prefix := "Unhandled switch case: "
		expected := make([]u8, len(prefix) + len(example.spelling))
		defer delete(expected)
		at := copy(expected, prefix)
		copy(expected[at:], example.spelling)
		testing.expect_value(t, messages[0].message, string(expected))
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 0})
		testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Was '#partial switch' wanted?")
		if example.pointer {continue}
		sink = Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
		testing.expect_value(t, retained_type_switch_unknown(input, &report, 3, instance), Error.None)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Unknown variant type, got 'Box($T=int)'")
			testing.expect_value(t, messages[0].primary, nodes[3].span)
		}
	}
}
