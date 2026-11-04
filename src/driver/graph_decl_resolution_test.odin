package driver

import "../semantic"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
retained_declarations_reenter_their_own_file :: proc(t: ^testing.T) {
	first := check_text("a.odin", "package p\ncaller :: 1\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 1, keep_parsed = true)
	defer check_free(&first)
	second := check_text("b.odin", "package p\np, q :: 2, 4\nsum :: 2 + 4\nn: i8 : 127\ntoo_large: i8 : 300\nrounded: f32 : 16777216.0 + 1.0\nbad :: 1 / 0\nnegative: u8 : -1\nwide: i128 : 170141183460469231731687303715884105728\nparenthesized: i8 : (-129)\nlimit: u8 : -255\nnear: u8 : -254\nrune_overflow: i8 : '\\u00e9'\n", context.allocator, Build_Config{"windows", "amd64"}, inspect_package = true, file_id = 2, keep_parsed = true)
	defer check_free(&second)
	bundles := [?]^Check_Bundle{&first, &second}
	trees: [2]syntax.Tree
	defer for &tree in trees {syntax.destroy_tree(&tree)}
	for bundle, i in bundles {
		if !testing.expect(t, bundle.front_parsed != nil) {return}
		nodes := (^Parsed_Unit_Data)(bundle.front_parsed).file_nodes
		error: syntax.Error
		trees[i], error = syntax.create_tree(bundle.snapshot, bundle.front_input[:bundle.front_input_count], nodes, context.allocator)
		if !testing.expect_value(t, error, syntax.Error.None) {return}
	}
	artifact, artifact_error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	checker, checker_error := semantic.create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, semantic.Error.None) {return}
	defer semantic.destroy_retained_checker(&checker)
	universe, _ := semantic.artifact_scope(artifact, 0, .Universe)
	if !testing.expect_value(t, semantic.retained_initialize_universe(checker, universe, default_check_description(), {}, {bedrock_known = true}), semantic.Error.None) {return}
	pkg, _ := semantic.artifact_scope(artifact, universe, .Package)
	scopes: [2]semantic.Scope_ID
	for &scope in scopes {scope, _ = semantic.artifact_scope(artifact, pkg, .File)}
	first_declarations: [1]semantic.Collected_Declaration
	first_result, first_error := semantic.collect_file_declarations(artifact, pkg, scopes[0], first.snapshot, trees[0], first_declarations[:])
	if !testing.expect_value(t, first_error, semantic.Error.None) || !testing.expect_value(t, first_result.count, 1) {return}
	declarations: [13]semantic.Collected_Declaration
	result, result_error := semantic.collect_file_declarations(artifact, pkg, scopes[1], second.snapshot, trees[1], declarations[:])
	if !testing.expect_value(t, result_error, semantic.Error.None) || !testing.expect_value(t, result.count, 13) {return}
	for declaration in declarations {
		if !testing.expect_value(t, semantic.retained_register_declaration(checker, scopes[1], declaration), semantic.Error.None) {return}
	}
	testing.expect_value(t, semantic.retained_register_declaration(checker, scopes[1], declarations[0]), semantic.Error.None)
	files := [?]semantic.Retained_Declaration_File{
		{file = 1, scope = scopes[0], snapshot = first.snapshot, tree = trees[0],
		 number_reader = {user_data = &first, decode = graph_decode_number_literal},
		 text_reader = {user_data = &first, decode = graph_decode_text_literal}},
		{file = 2, scope = scopes[1], snapshot = second.snapshot, tree = trees[1],
		 number_reader = {user_data = &second, decode = graph_decode_number_literal},
		 text_reader = {user_data = &second, decode = graph_decode_text_literal}},
	}
	input := semantic.Retained_Check_Input{
		checker = checker, tree = trees[0], scope = scopes[0], node = 1, snapshot = first.snapshot,
		description = default_check_description(), scratch = context.allocator,
		declaration_files = files[:],
	}
	report: semantic.Uncovered_Report
	_, unregistered := semantic.retained_resolve_declaration(input, first_declarations[0].symbol, &report)
	testing.expect_value(t, unregistered, semantic.Error.Unresolved)
	missing := input
	missing.declaration_files = files[:1]
	_, uncovered := semantic.retained_resolve_declaration(missing, declarations[0].symbol, &report)
	testing.expect_value(t, uncovered, semantic.Error.Uncovered_Construct)
	buffer: [128]u8
	for text, i in ([?]string{"2", "4", "6"}) {
		value, resolve_error := semantic.retained_resolve_declaration(input, declarations[i].symbol, &report)
		if !testing.expect_value(t, resolve_error, semantic.Error.None) {return}
		testing.expect_value(t, value.mode, semantic.Addressing_Mode.Constant)
		testing.expect_value(t, value.symbol, declarations[i].symbol)
		formatted, format_error := semantic.retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
		testing.expect_value(t, format_error, semantic.Error.None)
		testing.expect_value(t, formatted, text)
		repeated, repeated_error := semantic.retained_resolve_declaration(missing, declarations[i].symbol, &report)
		testing.expect_value(t, repeated_error, semantic.Error.None)
		testing.expect_value(t, repeated.exact, value.exact)
	}
	i8_symbol, _ := semantic.lookup_name(artifact, scopes[1], "i8")
	i8_type, _ := semantic.symbol_type(artifact, i8_symbol)
	typed, typed_error := semantic.retained_resolve_declaration(input, declarations[3].symbol, &report)
	if !testing.expect_value(t, typed_error, semantic.Error.None) {return}
	testing.expect_value(t, typed.mode, semantic.Addressing_Mode.Constant)
	testing.expect_value(t, typed.type, i8_type)
	typed_text, typed_format_error := semantic.retained_exact_format(checker, typed.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, typed_format_error, semantic.Error.None)
	testing.expect_value(t, typed_text, "127")
	typed_again, typed_again_error := semantic.retained_resolve_declaration(missing, declarations[3].symbol, &report)
	testing.expect_value(t, typed_again_error, semantic.Error.None)
	testing.expect_value(t, typed_again.exact, typed.exact)
	testing.expect_value(t, typed_again.type, typed.type)

	f32_symbol, _ := semantic.lookup_name(artifact, scopes[1], "f32")
	f32_type, _ := semantic.symbol_type(artifact, f32_symbol)
	rounded, rounded_error := semantic.retained_resolve_declaration(input, declarations[5].symbol, &report)
	if !testing.expect_value(t, rounded_error, semantic.Error.None) {return}
	testing.expect_value(t, rounded.type, f32_type)
	rounded_text, rounded_format_error := semantic.retained_exact_format(checker, rounded.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, rounded_format_error, semantic.Error.None)
	testing.expect_value(t, rounded_text, "16777216.00000000000000000")

	_, overflow_error := semantic.retained_resolve_declaration(input, declarations[4].symbol, &report)
	testing.expect_value(t, overflow_error, semantic.Error.Uncovered_Construct)
	unresolved_type, type_error := semantic.symbol_type(artifact, declarations[4].symbol)
	testing.expect_value(t, type_error, semantic.Error.None)
	testing.expect_value(t, unresolved_type, semantic.Type_ID(0))
	short_messages: [1]diagnostic.Message
	short_text: [256]u8
	short_sink := semantic.Retained_Diagnostic_Sink{messages = short_messages[:], text = short_text[:]}
	short_input := input
	short_input.diagnostics = &short_sink
	_, short_error := semantic.retained_resolve_declaration(short_input, declarations[4].symbol, &report)
	testing.expect_value(t, short_error, semantic.Error.Exhausted)
	testing.expect_value(t, short_sink.message_count, 0)
	messages: [9]diagnostic.Message
	notes: [9]string
	text: [2048]u8
	sink := semantic.Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	diagnostic_input := input
	diagnostic_input.diagnostics = &sink
	for example in ([7]struct{index: int, message: string, notes: [2]string, note_count: int}{
		{4, "Cannot convert numeric value '300' from '300' to 'i8' from 'untyped integer'",
		 {"\tThe maximum value that can be represented by 'i8' is '127'", ""}, 1},
		{7, "Cannot convert numeric value '-1' from '-1' to 'u8' from 'untyped integer'",
		 {"\tA negative value cannot be represented by the unsigned integer type 'u8'", "\tSuggestion: ~u8(0)"}, 2},
		{8, "Cannot convert numeric value '170141183460469231731687303715884105728' from '170141183460469231731687303715884105728' to 'i128' from 'untyped integer'",
		 {"\tThe maximum value that can be represented by 'i128' is '170141183460469231731687303715884105727'", ""}, 1},
		{9, "Cannot convert numeric value '-129' from '-129' to 'i8' from 'untyped integer'",
		 {"\tThe maximum value that can be represented by 'i8' is '-128'", ""}, 1},
		{10, "Cannot convert numeric value '-255' from '-255' to 'u8' from 'untyped integer'",
		 {"\tA negative value cannot be represented by the unsigned integer type 'u8'", ""}, 1},
		{11, "Cannot convert numeric value '-254' from '-254' to 'u8' from 'untyped integer'",
		 {"\tA negative value cannot be represented by the unsigned integer type 'u8'", "\tSuggestion: ~u8(253)"}, 2},
		{12, "Cannot convert numeric value '233' from ''\\u00e9'' to 'i8' from 'untyped rune'",
		 {"\tThe maximum value that can be represented by 'i8' is '127'", ""}, 1},
	}) {
		before := sink.message_count
		invalid, finding_error := semantic.retained_resolve_declaration(diagnostic_input, declarations[example.index].symbol, &report)
		if !testing.expect_value(t, finding_error, semantic.Error.None) {return}
		testing.expect_value(t, invalid.mode, semantic.Addressing_Mode.Invalid)
		if !testing.expect_value(t, sink.message_count, before + 1) {return}
		testing.expect_value(t, messages[before].message, example.message)
		testing.expect_value(t, messages[before].primary, invalid.provenance.span)
		if testing.expect_value(t, len(messages[before].notes), example.note_count) {
			for i in 0..<example.note_count {testing.expect_value(t, messages[before].notes[i], example.notes[i])}
		}
		repeated, repeated_error := semantic.retained_resolve_declaration(diagnostic_input, declarations[example.index].symbol, &report)
		testing.expect_value(t, repeated_error, semantic.Error.None)
		testing.expect_value(t, repeated.mode, semantic.Addressing_Mode.Invalid)
		testing.expect_value(t, sink.message_count, before + 1)
		_, no_sink_error := semantic.retained_resolve_declaration(input, declarations[example.index].symbol, &report)
		testing.expect_value(t, no_sink_error, semantic.Error.Uncovered_Construct)
	}
	_, invalid_error := semantic.retained_resolve_declaration(diagnostic_input, declarations[6].symbol, &report)
	testing.expect_value(t, invalid_error, semantic.Error.Uncovered_Construct)
	if testing.expect_value(t, sink.message_count, 8) {
		testing.expect_value(t, messages[7].message, "Division by zero not allowed")
	}
	invalid_type, invalid_type_error := semantic.symbol_type(artifact, declarations[6].symbol)
	testing.expect_value(t, invalid_type_error, semantic.Error.None)
	testing.expect_value(t, invalid_type, semantic.Type_ID(0))
}
