package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_generic_simd_signature and its wrapped form.
@(test)
retained_generic_simd_obligations_require_valid_lanes :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	element, _ := retained_typed_basic(artifact, .U32)
	vector, vector_error := retained_simd_type(artifact, element, 4)
	if !testing.expect_value(t, vector_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	input := Retained_Check_Input{checker = checker, description = target.windows_amd64()}
	path: [65]Type_ID
	cycle, known := retained_generic_self_cycle(input, data, vector, 0, &path, 0)
	testing.expect(t, !cycle && known)
	data.types[int(vector) - 1].count = 3
	cycle, known = retained_generic_self_cycle(input, data, vector, 0, &path, 0)
	testing.expect(t, !cycle && !known)
}

@(private="package")
retained_simd_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Integer || len(output) == 0 {return {}, false, .Invalid_Value}
	output[0] = (^u8)(user_data)^
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

@(test)
retained_simd_identity_layout_and_validation :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	float, _ := retained_typed_basic(artifact, .F32)
	named, _ := artifact_distinct(artifact, float)
	vector, error := retained_simd_type(artifact, float, 4)
	if !testing.expect_value(t, error, Error.None) {return}
	copy, _ := retained_simd_type(artifact, float, 4)
	different_count, _ := retained_simd_type(artifact, float, 8)
	named_vector, _ := retained_simd_type(artifact, named, 4)
	array, _ := artifact_array(artifact, float, 4)
	for example in ([?]struct {other: Type_ID, equal: bool}{
		{copy, true}, {different_count, false}, {named_vector, false}, {array, false},
	}) {
		equal, equal_error := types_equal(artifact, vector, example.other)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect_value(t, equal, example.equal)
	}
	size, alignment, extent_error := type_extent(artifact, vector, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, alignment, u64(16))
	description := target.windows_amd64()
	description.layout.max_simd_align = 2
	_, alignment, extent_error = type_extent(artifact, vector, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, alignment, u64(2))
	for count in ([?]u64{0, 3, 128, max(u64)}) {
		_, error = retained_simd_type(artifact, float, count)
		testing.expect_value(t, error, Error.Invalid_Value)
	}
	for basic in ([?]target.Basic_Kind{.Bool, .B64, .I8, .U64, .Rune, .Int, .F16, .F64, .Rawptr}) {
		element, _ := retained_typed_basic(artifact, basic)
		_, error = retained_simd_type(artifact, element, 4)
		testing.expect_value(t, error, Error.None)
	}
	for basic in ([?]target.Basic_Kind{.I128, .U128, .I32le, .F32be, .Complex64, .String}) {
		element, _ := retained_typed_basic(artifact, basic)
		_, error = retained_simd_type(artifact, element, 4)
		testing.expect_value(t, error, Error.Invalid_Kind)
	}
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	_, error = retained_simd_type(artifact, untyped, 4)
	testing.expect_value(t, error, Error.Invalid_Kind)
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
}

@(test)
retained_simd_resolves_valid_syntax_and_fails_closed :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, digit: u8, valid: bool}{
		{"#simd #simd[4]f32", 4, true}, {"#simd #simd[3]f32", 3, false},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input.odin", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Hash, span = {1, 0, 1}, origin = 0},
			{kind = .Identifier, span = {1, 1, 5}, origin = 1},
			{kind = .Hash, span = {1, 6, 7}, origin = 2},
			{kind = .Identifier, span = {1, 7, 11}, origin = 3},
			{kind = .Open_Bracket, span = {1, 11, 12}, origin = 4},
			{kind = .Integer, span = {1, 12, 13}, origin = 5},
			{kind = .Close_Bracket, span = {1, 13, 14}, origin = 6},
			{kind = .Identifier, span = {1, 14, 17}, origin = 7},
			{kind = .EOF, span = {1, 17, 17}, origin = 8},
		}

		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 17}, tokens = {0, 9}},
			{kind = .Type_Directive, parent = 1, span = {1, 0, 17}, tokens = {0, 8}},
			{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
			{kind = .Type_Directive, parent = 2, span = {1, 6, 17}, tokens = {2, 8}},
			{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {2, 3}},
			{kind = .Name, parent = 5, span = {1, 7, 11}, tokens = {3, 4}},
			{kind = .Array_Type, parent = 5, span = {1, 11, 17}, tokens = {4, 8}},
			{kind = .Type_Parameters, parent = 8, span = {1, 11, 14}, tokens = {4, 7}},
			{kind = .Literal_Expression, parent = 9, span = {1, 12, 13}, tokens = {5, 6}},
			{kind = .Identifier_Expression, parent = 8, span = {1, 14, 17}, tokens = {7, 8}},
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
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		scope, _ := artifact_scope(artifact, universe, .File)
		digit := example.digit
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
			number_reader = {decode = retained_simd_test_number, user_data = &digit},
		}
		report: Uncovered_Report
		resolved, error := retained_resolve_type(input, &report)
		if !example.valid {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, report.node_counts[int(syntax.Kind.Type_Directive)], u64(1))
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		info, info_error := type_info(artifact, resolved)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.kind, Type_Kind.SIMD)
		testing.expect_value(t, info.count, u64(4))
	}
}

// Reference: m3_retained_simd_limit.
@(test)
retained_simd_oversize_keeps_unproven_vector_type :: proc(t: ^testing.T) {
	text := "#simd[128]f32"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 5}, origin = 1},
		{kind = .Open_Bracket, span = {1, 5, 6}, origin = 2},
		{kind = .Integer, span = {1, 6, 9}, origin = 3},
		{kind = .Close_Bracket, span = {1, 9, 10}, origin = 4},
		{kind = .Identifier, span = {1, 10, 13}, origin = 5},
		{kind = .EOF, span = {1, 13, 13}, origin = 6},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 7}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 13}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
		{kind = .Array_Type, parent = 2, span = {1, 5, 13}, tokens = {2, 6}},
		{kind = .Type_Parameters, parent = 5, span = {1, 5, 10}, tokens = {2, 5}},
		{kind = .Literal_Expression, parent = 6, span = {1, 6, 9}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 10, 13}, tokens = {5, 6}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	scope, _ := artifact_scope(artifact, universe, .File)
	digits := [3]u8{1, 2, 8}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {decode = retained_literal_test_operand_number, user_data = &number},
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.SIMD)
	testing.expect_value(t, info.count, u64(128))
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 6, 9})
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].message, "#simd support a maximum element count of 64, got 128")
	}
}

// Reference: m3_retained_simd_count and m3_retained_simd_zero.
@(test)
retained_simd_invalid_count_recovers_as_array :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, count: u8, message: string}{
		{"#simd[3]f32", 3, "Invalid length for #simd, expected a power of two length, got '3'"},
		{"#simd[0]f32", 0, "Invalid length for #simd, expected a power of two length, got '0'"},
	}) {
		snapshot, source_error := source.create_snapshot(1, "input.odin", example.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Hash, span = {1, 0, 1}, origin = 0},
			{kind = .Identifier, span = {1, 1, 5}, origin = 1},
			{kind = .Open_Bracket, span = {1, 5, 6}, origin = 2},
			{kind = .Integer, span = {1, 6, 7}, origin = 3},
			{kind = .Close_Bracket, span = {1, 7, 8}, origin = 4},
			{kind = .Identifier, span = {1, 8, 11}, origin = 5},
			{kind = .EOF, span = {1, 11, 11}, origin = 6},
		}

		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 7}},
			{kind = .Type_Directive, parent = 1, span = {1, 0, 11}, tokens = {0, 6}},
			{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
			{kind = .Array_Type, parent = 2, span = {1, 5, 11}, tokens = {2, 6}},
			{kind = .Type_Parameters, parent = 5, span = {1, 5, 8}, tokens = {2, 5}},
			{kind = .Literal_Expression, parent = 6, span = {1, 6, 7}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 8, 11}, tokens = {5, 6}},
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
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		scope, _ := artifact_scope(artifact, universe, .File)
		digit := example.count
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
			number_reader = {decode = retained_simd_test_number, user_data = &digit},
		}
		report: Uncovered_Report
		_, missing_sink := retained_resolve_type(input, &report)
		testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
		messages: [2]diagnostic.Message
		storage: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
		input.diagnostics = &sink
		resolved, error := retained_resolve_type(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		info, info_error := type_info(artifact, resolved)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.kind, Type_Kind.Array)
		testing.expect_value(t, info.count, u64(example.count))
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].primary, source.Span{1, 6, 7})
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].message, example.message)
		}
	}
}

// Reference: m3_retained_simd_element_over_count.
@(test)
retained_simd_invalid_element_recovers_as_array :: proc(t: ^testing.T) {
	text := "#simd[3]i32le"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 5}, origin = 1},
		{kind = .Open_Bracket, span = {1, 5, 6}, origin = 2},
		{kind = .Integer, span = {1, 6, 7}, origin = 3},
		{kind = .Close_Bracket, span = {1, 7, 8}, origin = 4},
		{kind = .Identifier, span = {1, 8, 13}, origin = 5},
		{kind = .EOF, span = {1, 13, 13}, origin = 6},
	}

	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 7}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 13}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}},
		{kind = .Array_Type, parent = 2, span = {1, 5, 13}, tokens = {2, 6}},
		{kind = .Type_Parameters, parent = 5, span = {1, 5, 8}, tokens = {2, 5}},
		{kind = .Literal_Expression, parent = 6, span = {1, 6, 7}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 8, 13}, tokens = {5, 6}},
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
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	scope, _ := artifact_scope(artifact, universe, .File)
	digit: u8 = 3
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {decode = retained_simd_test_number, user_data = &digit},
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Array)
	testing.expect_value(t, info.count, u64(3))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 8, 13})
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[0].message, "Invalid element type for #simd, expected an integer, float, boolean, or 'rawptr' with no specific endianness, got 'i32le'")
	}
	u8_type, _ := retained_typed_basic(artifact, .U8)
	slice, slice_error := artifact_slice(artifact, u8_type)
	if !testing.expect_value(t, slice_error, Error.None) {return}
	slice_scope, _ := artifact_scope(artifact, universe, .File)
	_, _ = artifact_symbol(artifact, "i32le", slice_scope, .Type_Name, slice, false, {1, 8, 13})
	input.scope = slice_scope
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	_, slice_error = retained_resolve_type(input, &report)
	testing.expect_value(t, slice_error, Error.None)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Invalid element type for #simd, expected an integer, float, boolean, or 'rawptr' with no specific endianness, got '[]u8'")
	}
}
