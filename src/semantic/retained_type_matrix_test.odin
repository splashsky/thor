package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_matrix_test_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	if token.kind != .Integer || len(output) == 0 {return {}, false, .Invalid_Value}
	output[0] = (^u8)(user_data)^ if user_data != nil else (2 if token.origin == 4 else 3)
	return literal.Number{kind = .Integer, base = 10, digits = output[:1]}, true, .None
}

@(private="package")
retained_matrix_test_source_number :: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (literal.Number, bool, Error) {
	view, error := source.view(source.Snapshot(user_data))
	if error != .None || token.kind != .Integer || token.span.end > u64(len(view.text)) ||
	   token.span.end < token.span.start || token.span.end - token.span.start > u64(len(output)) {
		return {}, false, .Invalid_Value
	}

	@(test)
	retained_matrix_omitted_dimensions_fail_closed :: proc(t: ^testing.T) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		scope, _ := artifact_scope(artifact, 0, .Universe)
		for missing_row in ([?]bool{false, true}) {
			text := "matrix[,2]f64" if missing_row else "matrix[2,]f64"
			snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
			tokens := [?]syntax.Token{
				{kind = .Kw_Matrix, span = {1, 0, 6}, origin = 0},
				{kind = .Open_Bracket, span = {1, 6, 7}, origin = 1},
				{kind = .Integer, span = {1, 7, 8}, origin = 2},
				{kind = .Comma, span = {1, 8, 9}, origin = 3},
				{kind = .Close_Bracket, span = {1, 9, 10}, origin = 4},
				{kind = .Identifier, span = {1, 10, 13}, origin = 5},
				{kind = .EOF, span = {1, 13, 13}, origin = 6},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 13}, tokens = {0, 7}},
				{kind = .Matrix_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 6}},
				{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
				{kind = .Type_Parameters, parent = 2, span = {1, 6, 10}, tokens = {1, 5}},
				{kind = .Literal_Expression, parent = 4, span = {1, 7, 8}, tokens = {2, 3}},
				{kind = .Operator, parent = 4, span = {1, 8, 9}, tokens = {3, 4}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 10, 13}, tokens = {5, 6}},
			}
			if missing_row {
				tokens[2].kind, tokens[3].kind = .Comma, .Integer
				nodes[4].kind, nodes[5].kind = .Operator, .Literal_Expression
			}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if testing.expect_value(t, tree_error, syntax.Error.None) {
				input := Retained_Check_Input{
					checker = checker, scope = scope, tree = tree, node = 2, snapshot = snapshot,
					description = target.windows_amd64(), scratch = context.allocator,
				}
				report: Uncovered_Report
				_, _, error := retained_matrix_dimensions(input, 4, &report)
				testing.expect_value(t, error, Error.Uncovered_Construct)
				testing.expect_value(t, report.first_kind, syntax.Kind.Matrix_Type)
				testing.expect_value(t, report.first, nodes[1].span)
				syntax.destroy_tree(&tree)
			}
			source.destroy_snapshot(&snapshot)
		}
	}
	digits := view.text[int(token.span.start):int(token.span.end)]
	for byte, i in transmute([]u8)digits {
		if byte < '0' || byte > '9' {return {}, false, .Invalid_Value}
		output[i] = byte - '0'
	}
	return literal.Number{kind = .Integer, base = 10, digits = output[:len(digits)]}, true, .None
}

@(test)
retained_matrix_identity_layout_and_validation :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	complex, _ := retained_typed_basic(artifact, .Complex64)
	float, _ := retained_typed_basic(artifact, .F32)
	named_float, _ := artifact_distinct(artifact, float)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	quaternion, _ := retained_typed_basic(artifact, .Quaternion64)
	untyped, _ := retained_untyped_basic(artifact, .Integer)
	column, error := retained_matrix_type(artifact, complex, 2, 3, false)
	if !testing.expect_value(t, error, Error.None) {return}
	copy: Type_ID
	copy, error = retained_matrix_type(artifact, complex, 2, 3, false)
	if !testing.expect_value(t, error, Error.None) {return}
	row: Type_ID
	row, error = retained_matrix_type(artifact, complex, 2, 3, true)
	if !testing.expect_value(t, error, Error.None) {return}
	equal, equal_error := types_equal(artifact, column, copy)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	equal, equal_error = types_equal(artifact, column, row)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	size, alignment, extent_error := type_extent(artifact, row, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(48))
	testing.expect_value(t, alignment, u64(4))
	description := target.windows_amd64()
	description.layout.max_simd_align = 2
	_, alignment, extent_error = type_extent(artifact, column, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, alignment, u64(2))
	for element in ([?]Type_ID{boolean, quaternion, untyped}) {
		_, error = retained_matrix_type(artifact, element, 2, 3, false)
		testing.expect_value(t, error, Error.Invalid_Kind)
	}
	for dimensions in ([?][2]u64{{0, 3}, {2, 0}, {8, 9}, {65, 1}, {max(u64), max(u64)}}) {
		_, error = retained_matrix_type(artifact, float, dimensions[0], dimensions[1], false)
		testing.expect_value(t, error, Error.Invalid_Value)
	}
	_, error = retained_matrix_type(artifact, named_float, 8, 8, false)
	testing.expect_value(t, error, Error.None)
}

@(test)
retained_matrix_rejects_legacy_publication :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, false, 8)
	_, error := retained_matrix_type(artifact, integer, 2, 3, true)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, publish_artifact(artifact), Error.Invalid_Kind)
}

@(test)
retained_matrix_resolves_row_major_syntax :: proc(t: ^testing.T) {
	text := "#row_major matrix[2,3]f32"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}, origin = 0},
		{kind = .Identifier, span = {1, 1, 10}, origin = 1},
		{kind = .Kw_Matrix, span = {1, 11, 17}, origin = 2},
		{kind = .Open_Bracket, span = {1, 17, 18}, origin = 3},
		{kind = .Integer, span = {1, 18, 19}, origin = 4},
		{kind = .Comma, span = {1, 19, 20}, origin = 5},
		{kind = .Integer, span = {1, 20, 21}, origin = 6},
		{kind = .Close_Bracket, span = {1, 21, 22}, origin = 7},
		{kind = .Identifier, span = {1, 22, 25}, origin = 8},
		{kind = .EOF, span = {1, 25, 25}, origin = 9},
	}

	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 25}, tokens = {0, 10}},
		{kind = .Type_Directive, parent = 1, span = {1, 0, 25}, tokens = {0, 9}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 10}, tokens = {1, 2}},
		{kind = .Matrix_Type, parent = 2, span = {1, 11, 25}, tokens = {2, 9}},
		{kind = .Operator, parent = 5, span = {1, 11, 17}, tokens = {2, 3}},
		{kind = .Type_Parameters, parent = 5, span = {1, 17, 22}, tokens = {3, 8}},
		{kind = .Literal_Expression, parent = 7, span = {1, 18, 19}, tokens = {4, 5}},
		{kind = .Operator, parent = 7, span = {1, 19, 20}, tokens = {5, 6}},
		{kind = .Literal_Expression, parent = 7, span = {1, 20, 21}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 22, 25}, tokens = {8, 9}},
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
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {decode = retained_matrix_test_number},
	}
	report: Uncovered_Report
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Matrix)
	testing.expect_value(t, info.rows, u64(2))
	testing.expect_value(t, info.cols, u64(3))
	testing.expect(t, info.matrix_row_major)
	zero_snapshot, zero_source_error := source.create_snapshot(1, "input.odin", "#row_major matrix[0,0]f32", context.allocator)
	if !testing.expect_value(t, zero_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&zero_snapshot)
	zero_tree, zero_tree_error := syntax.create_tree(zero_snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, zero_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&zero_tree)
	digit: u8 = 0
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.snapshot, input.tree = zero_snapshot, zero_tree
	input.number_reader.user_data = &digit
	input.diagnostics = &sink
	recovered, recovered_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, recovered_error, Error.None) {return}
	zero_info, zero_info_error := type_info(artifact, recovered)
	testing.expect_value(t, zero_info_error, Error.None)
	testing.expect(t, zero_info.matrix_row_major)
	testing.expect_value(t, zero_info.rows, u64(0))
	testing.expect_value(t, zero_info.cols, u64(0))
	testing.expect_value(t, sink.message_count, 2)
	limit_snapshot, limit_source_error := source.create_snapshot(1, "input.odin", "#row_major matrix[9,9]f32", context.allocator)
	if !testing.expect_value(t, limit_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&limit_snapshot)
	limit_tree, limit_tree_error := syntax.create_tree(limit_snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, limit_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&limit_tree)
	digit = 9
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.snapshot, input.tree = limit_snapshot, limit_tree
	limited, limited_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, limited_error, Error.None) {return}
	limit_info, limit_info_error := type_info(artifact, limited)
	testing.expect_value(t, limit_info_error, Error.None)
	testing.expect(t, limit_info.matrix_row_major)
	testing.expect_value(t, limit_info.rows, u64(9))
	testing.expect_value(t, limit_info.cols, u64(9))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 11, 25})
		testing.expect_value(t, messages[0].message, "Matrix types are limited to a maximum of 64 elements, got 9 by 9 (81 elements)")
	}
}

// Reference: m3_retained_matrix_both_zero.
@(test)
retained_matrix_checks_both_zero_dimensions :: proc(t: ^testing.T) {
	text := "matrix[0,0]i8"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Matrix, span = {1, 0, 6}, origin = 0},
		{kind = .Open_Bracket, span = {1, 6, 7}, origin = 1},
		{kind = .Integer, span = {1, 7, 8}, origin = 2},
		{kind = .Comma, span = {1, 8, 9}, origin = 3},
		{kind = .Integer, span = {1, 9, 10}, origin = 4},
		{kind = .Close_Bracket, span = {1, 10, 11}, origin = 5},
		{kind = .Identifier, span = {1, 11, 13}, origin = 6},
		{kind = .EOF, span = {1, 13, 13}, origin = 7},
	}

	// Reference: m3_retained_matrix_limit and m3_retained_matrix_limit_zero.
	@(test)
	retained_matrix_limit_preserves_dimensions_and_diagnostics :: proc(t: ^testing.T) {
		examples := [?]struct {
			rows, columns: string,
			first, second: string,
			uncovered: bool,
		}{
			{"9", "9", "Matrix types are limited to a maximum of 64 elements, got 9 by 9 (81 elements)", "", false},
			{"0", "65", "Invalid matrix row count, expected 1+ rows, got 0", "Matrix types are limited to a maximum of 64 elements, got 0 by 65 (0 elements)", false},
			{"65", "0", "Invalid matrix column count, expected 1+ columns, got 0", "Matrix types are limited to a maximum of 64 elements, got 65 by 0 (0 elements)", false},
			{"268435456", "2", "", "", true},
			{"8", "8", "", "", false},
		}
		for example in examples {
			text_buffer: [64]u8
			at := copy(text_buffer[:], "matrix[")
			row_start := u64(at)
			at += copy(text_buffer[at:], example.rows)
			row_end := u64(at)
			at += copy(text_buffer[at:], ",")
			column_start := u64(at)
			at += copy(text_buffer[at:], example.columns)
			column_end := u64(at)
			at += copy(text_buffer[at:], "]i8")
			end := u64(at)
			snapshot, source_error := source.create_snapshot(1, "input.odin", string(text_buffer[:at]), context.allocator)
			if !testing.expect_value(t, source_error, source.Error.None) {return}
			defer source.destroy_snapshot(&snapshot)
			tokens := [?]syntax.Token{
				{kind = .Kw_Matrix, span = {1, 0, 6}, origin = 0},
				{kind = .Open_Bracket, span = {1, 6, 7}, origin = 1},
				{kind = .Integer, span = {1, row_start, row_end}, origin = 2},
				{kind = .Comma, span = {1, row_end, column_start}, origin = 3},
				{kind = .Integer, span = {1, column_start, column_end}, origin = 4},
				{kind = .Close_Bracket, span = {1, column_end, column_end + 1}, origin = 5},
				{kind = .Identifier, span = {1, column_end + 1, end}, origin = 6},
				{kind = .EOF, span = {1, end, end}, origin = 7},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, end}, tokens = {0, 8}},
				{kind = .Matrix_Type, parent = 1, span = {1, 0, end}, tokens = {0, 7}},
				{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
				{kind = .Type_Parameters, parent = 2, span = {1, 6, column_end + 1}, tokens = {1, 6}},
				{kind = .Literal_Expression, parent = 4, span = {1, row_start, row_end}, tokens = {2, 3}},
				{kind = .Operator, parent = 4, span = {1, row_end, column_start}, tokens = {3, 4}},
				{kind = .Literal_Expression, parent = 4, span = {1, column_start, column_end}, tokens = {4, 5}},
				{kind = .Identifier_Expression, parent = 2, span = {1, column_end + 1, end}, tokens = {6, 7}},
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
			messages: [2]diagnostic.Message
			storage: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
			input := Retained_Check_Input{
				checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
				description = description, scratch = context.allocator, diagnostics = &sink,
				number_reader = {decode = retained_matrix_test_source_number, user_data = rawptr(snapshot)},
			}
			report: Uncovered_Report
			if example.first != "" {
				without_sink := input
				without_sink.diagnostics = nil
				_, missing_sink := retained_resolve_type(without_sink, &report)
				testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
			}
			resolved, error := retained_resolve_type(input, &report)
			if example.uncovered {
				testing.expect_value(t, error, Error.Uncovered_Construct)
				testing.expect_value(t, sink.message_count, 0)
				continue
			}
			if !testing.expect_value(t, error, Error.None) {return}
			info, info_error := type_info(artifact, resolved)
			testing.expect_value(t, info_error, Error.None)
			testing.expect_value(t, info.kind, Type_Kind.Matrix)
			path: [65]Type_ID
			testing.expect_value(t, retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0), example.first == "")
			expected_count := (1 if example.first != "" else 0) + (1 if example.second != "" else 0)
			if testing.expect_value(t, sink.message_count, expected_count) && expected_count > 0 {
				testing.expect_value(t, messages[0].message, example.first)
				if expected_count == 2 {testing.expect_value(t, messages[1].message, example.second)}
				testing.expect_value(t, messages[expected_count - 1].primary, source.Span{1, 0, end})
			}
		}
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 8}},
		{kind = .Matrix_Type, parent = 1, span = {1, 0, 13}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Type_Parameters, parent = 2, span = {1, 6, 11}, tokens = {1, 6}},
		{kind = .Literal_Expression, parent = 4, span = {1, 7, 8}, tokens = {2, 3}},
		{kind = .Operator, parent = 4, span = {1, 8, 9}, tokens = {3, 4}},
		{kind = .Literal_Expression, parent = 4, span = {1, 9, 10}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 11, 13}, tokens = {6, 7}},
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
	digit: u8 = 0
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
	testing.expect_value(t, info.kind, Type_Kind.Matrix)
	testing.expect_value(t, info.rows, u64(0))
	testing.expect_value(t, info.cols, u64(0))
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 7, 8})
		testing.expect_value(t, messages[0].message, "Invalid matrix row count, expected 1+ rows, got 0")
		testing.expect_value(t, messages[1].primary, source.Span{1, 9, 10})
		testing.expect_value(t, messages[1].message, "Invalid matrix column count, expected 1+ columns, got 0")
	}
}
