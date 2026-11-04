package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_intrinsic_type_fields.
@(test)
retained_builtin_type_fields_find_direct_and_promoted_fields :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, found: bool, promoted: bool}{
		{"direct", true, false}, {"field", true, true}, {"missing", false, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		inner_scope, _ := artifact_scope(f.artifact, 0, .Block)
		_, _ = artifact_symbol(f.artifact, "field", inner_scope, .Variable, integer, false, {})
		inner, _ := retained_struct_type(f.artifact, inner_scope)
		pointer, _ := artifact_pointer(f.artifact, inner)
		outer_scope, _ := artifact_scope(f.artifact, 0, .Block)
		carrier, _ := artifact_symbol(f.artifact, "inner", outer_scope, .Variable, pointer, false, {})
		_ = retained_struct_add_using(f.artifact, outer_scope, carrier, {})
		_ = retained_struct_using_names(f.artifact, outer_scope, context.allocator)
		_, _ = artifact_symbol(f.artifact, "direct", outer_scope, .Variable, boolean, false, {})
		outer, _ := retained_struct_type(f.artifact, outer_scope)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = outer})
		string_type, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string(example.name))
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
		input := retained_builtin_test_input(&f)
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.found)
		}
		result, error = check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type), &report)
		if example.found {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Type)
				expected := integer if example.promoted else boolean
				testing.expect_value(t, result.type, expected)
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_intrinsic_type_field_missing.
@(test)
retained_builtin_type_field_reports_missing_field :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_simd_test_make(t, &f, 1) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	_, _ = artifact_symbol(f.artifact, "field", members, .Variable, integer, false, {})
	struct_type, _ := retained_struct_type(f.artifact, members)
	_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = struct_type})
	string_type, _ := retained_untyped_basic(f.artifact, .String)
	exact, _ := retained_store_exact(data, 0, exact_string("missing"))
	_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [96]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "'missing' is not a field of type struct {field: i32}")
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
			testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
		}
	}
}

// Reference: m3builtin_type_field_large, m3builtin_type_field_composite.
@(test)
retained_builtin_type_field_reports_complex_missing_field :: proc(t: ^testing.T) {
	for large in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		members, _ := artifact_scope(f.artifact, 0, .Block)
		if large {
			for _ in 0..<17 {_, _ = artifact_symbol(f.artifact, "_", members, .Variable, integer, false, {})}
		} else {
			pointer, _ := artifact_pointer(f.artifact, integer)
			_, _ = artifact_symbol(f.artifact, "field", members, .Variable, pointer, false, {})
		}
		struct_type, _ := retained_struct_type(f.artifact, members)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = struct_type})
		string_type, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string("missing"))
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "'missing' is not a field of type struct {17 fields...}" if large else "'missing' is not a field of type struct {field: ^i32}"
				testing.expect_value(t, messages[0].message, expected)
				testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(private="package")
retained_builtin_type_expression_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test) -> bool {
	if !retained_builtin_test_make(t, f, "L(x)", .Identifier) {return false}
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	snapshot, snapshot_error := source.create_snapshot(1, "input", "L((T(x)),y)", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return false}
	f.snapshot = snapshot
	tokens := [12]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .Open_Paren, span = {1, 2, 3}, origin = 2}, {kind = .Identifier, span = {1, 3, 4}, origin = 3},
		{kind = .Open_Paren, span = {1, 4, 5}, origin = 4}, {kind = .Identifier, span = {1, 5, 6}, origin = 5},
		{kind = .Close_Paren, span = {1, 6, 7}, origin = 6}, {kind = .Close_Paren, span = {1, 7, 8}, origin = 7},
		{kind = .Comma, span = {1, 8, 9}, origin = 8}, {kind = .Identifier, span = {1, 9, 10}, origin = 9},
		{kind = .Close_Paren, span = {1, 10, 11}, origin = 10}, {kind = .EOF, span = {1, 11, 11}, origin = 11},
	}
	nodes := [10]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 12}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 11}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 11}, tokens = {1, 11}},
		{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 8}, tokens = {2, 8}},
		{kind = .Call_Expression, parent = 5, span = {1, 3, 7}, tokens = {3, 7}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Argument_List, parent = 6, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 5, 6}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 9, 10}, tokens = {9, 10}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return false}
	f.tree = tree
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return false}
	f.scope = universe
	return true
}

// Reference: m3builtin_offset_type_expression.
@(test)
retained_builtin_offsets_use_checked_type_expression :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_type_expression_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	byte, _ := retained_typed_basic(f.artifact, .U8)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	_, _ = artifact_symbol(f.artifact, "padding", members, .Variable, byte, false, {})
	_, _ = artifact_symbol(f.artifact, "y", members, .Variable, integer, false, {})
	record, _ := retained_struct_type(f.artifact, members)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = record})
	_, _ = retained_universe_add(data, "T", .Builtin, {mode = .Builtin, builtin = Builtin_ID(Builtin_Kind.Type_Of)})
	string_type, _ := retained_untyped_basic(f.artifact, .String)
	exact, _ := retained_store_exact(data, 0, exact_string("y"))
	_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
	for kind in ([2]Builtin_Kind{.Offset_Of, .Offset_Of_By_String}) {
		entries: [4]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "4")
		}
	}
}

// Reference: m3builtin_type_field_expression.
@(test)
retained_builtin_type_field_uses_checked_type_expression :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_type_expression_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	_, _ = artifact_symbol(f.artifact, "field", members, .Variable, integer, false, {})
	record, _ := retained_struct_type(f.artifact, members)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = record})
	_, _ = retained_universe_add(data, "T", .Builtin, {mode = .Builtin, builtin = Builtin_ID(Builtin_Kind.Type_Of)})
	string_type, _ := retained_untyped_basic(f.artifact, .String)
	exact, _ := retained_store_exact(data, 0, exact_string("field"))
	_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = string_type, exact = exact})
	entries: [4]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Field_Type), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Type)
		testing.expect_value(t, result.type, integer)
	}
	found, found_error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Intrinsic_Type_Has_Field), &report)
	if testing.expect_value(t, found_error, Error.None) {
		testing.expect_value(t, found.mode, Addressing_Mode.Constant)
		testing.expect_value(t, data.values[int(found.exact) - 1].value.boolean, true)
	}
}

// Reference: m3builtin_intrinsic_type_field_non_string.
@(test)
retained_builtin_type_fields_reject_non_string :: proc(t: ^testing.T) {
	for kind in ([2]Builtin_Kind{.Intrinsic_Type_Has_Field, .Intrinsic_Type_Field_Type}) {
		f: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &f, 1) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		members, _ := artifact_scope(f.artifact, 0, .Block)
		struct_type, _ := retained_struct_type(f.artifact, members)
		_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = struct_type})
		integer, _ := retained_untyped_basic(f.artifact, .Integer)
		exact, _ := retained_store_exact(data, 0, exact_test_int("1"))
		_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = integer, exact = exact})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [96]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected a constant string for field argument")
				testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
