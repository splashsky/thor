package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
retained_builtin_minmax_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test) -> bool {
	if !retained_builtin_test_make(t, f, "L(x,y,z)", .Identifier) {return false}
	syntax.destroy_tree(&f.tree)
	tokens := [9]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}},
		{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2},
		{kind = .Comma, span = {1, 3, 4}, origin = 3},
		{kind = .Identifier, span = {1, 4, 5}, origin = 4},
		{kind = .Comma, span = {1, 5, 6}, origin = 5},
		{kind = .Identifier, span = {1, 6, 7}, origin = 6},
		{kind = .Close_Paren, span = {1, 7, 8}, origin = 7},
		{kind = .EOF, span = {1, 8, 8}, origin = 8},
	}
	nodes := [7]syntax.Node{
		{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 6, 7}, tokens = {6, 7}},
	}
	tree, tree_error := syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return false}
	f.tree = tree
	universe, scope_error := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return false}
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return false}
	f.scope = universe
	return true
}

// Reference: m3builtin_minmax.
@(test)
retained_builtin_minmax_selects_later_equal_constant :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	first, _ := retained_typed_basic(f.artifact, .I8)
	second, _ := retained_typed_basic(f.artifact, .I16)
	third, _ := retained_typed_basic(f.artifact, .I32)
	one, _ := retained_store_exact(data, 0, exact_test_int("1"))
	two, _ := retained_store_exact(data, 0, exact_test_int("2"))
	for example in ([?]struct {name: string, type: Type_ID, exact: Exact_ID}{
		{"x", first, one}, {"y", second, one}, {"z", third, two},
	}) {
		_, error := retained_universe_add(data, example.name, .Constant, {mode = .Constant, type = example.type, exact = example.exact})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	input := retained_builtin_test_input(&f)
	for example in ([?]struct {kind: Builtin_Kind, type: Type_ID, exact: Exact_ID}{
		{.Min, second, one}, {.Max, third, two},
	}) {
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, result.type, example.type)
		testing.expect_value(t, result.exact, example.exact)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 8}})
	}
}

// Reference: m3builtin_minmax.
@(test)
retained_builtin_minmax_compares_exact_strings :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	string_type, _ := retained_untyped_basic(f.artifact, .String)
	for example in ([?]struct {name, value: string}{{"x", "z"}, {"y", "a"}, {"z", "m"}}) {
		exact, _ := retained_store_exact(data, 0, exact_string(example.value))
		_, error := retained_universe_add(data, example.name, .Constant, {mode = .Constant, type = string_type, exact = exact})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	input := retained_builtin_test_input(&f)
	for example in ([?]struct {kind: Builtin_Kind, want: string}{{.Min, "a"}, {.Max, "z"}}) {
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, data.values[int(result.exact) - 1].value.string_value, example.want)
	}
}

// Reference: m3builtin_minmax and m3builtin_max_invalid.
@(test)
retained_builtin_minmax_checks_runtime_and_argument_diagnostics :: proc(t: ^testing.T) {
	for invalid in ([2]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		boolean, _ := retained_untyped_basic(f.artifact, .Bool)
		for name in ([?]string{"x", "y", "z"}) {
			kind := integer
			mode := Addressing_Mode.Variable
			symbol_kind := Symbol_Kind.Variable
			exact: Exact_ID
			if invalid && name == "y" {
				kind = boolean
				mode = .Constant
				symbol_kind = .Constant
				exact, _ = retained_store_exact(data, 0, exact_bool(true))
			}
			_, error := retained_universe_add(data, name, symbol_kind, {mode = mode, type = kind, exact = exact})
			if !testing.expect_value(t, error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Max), &report)
		testing.expect_value(t, error, Error.None)
		if invalid {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, "Expected an ordered numeric type to 'max', got 'untyped bool'")
				testing.expect_value(t, messages[0].primary, source.Span{1, 4, 5})
			}
		} else {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, integer)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_minmax_mixed and m3builtin_minmax_mixed_overflow.
@(test)
retained_builtin_minmax_converts_untyped_runtime_arguments :: proc(t: ^testing.T) {
	for example in ([?]struct {variable: string, value: string, overflow: bool}{
		{"x", "2", false}, {"y", "2", false}, {"z", "256", true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .U8)
		distinct_type, _ := artifact_distinct(f.artifact, integer)
		untyped, _ := retained_untyped_basic(f.artifact, .Integer)
		exact, _ := retained_store_exact(data, 0, exact_test_int(example.value))
		for name in ([?]string{"x", "y", "z"}) {
			value := Retained_Operand{mode = .Constant, type = untyped, exact = exact}
			kind := Symbol_Kind.Constant
			if name == example.variable {
				value = {mode = .Variable, type = distinct_type}
				kind = .Variable
			}
			_, add_error := retained_universe_add(data, name, kind, value)
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Min), &report)
		if example.overflow {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			testing.expect_value(t, report.builtin_total, u64(1))
		} else if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, distinct_type)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_minmax_runtime_strings.
@(test)
retained_builtin_ordered_converts_runtime_strings :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, variable: string, cstring: bool}{
		{.Min, "x", false}, {.Min, "y", false}, {.Max, "z", false},
		{.Clamp, "x", false}, {.Max, "x", true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		typed, _ := retained_typed_basic(f.artifact, .String)
		if example.cstring {typed, _ = retained_typed_basic(f.artifact, .CString)}
		distinct_type, _ := artifact_distinct(f.artifact, typed)
		untyped, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string("a"))
		for name in ([?]string{"x", "y", "z"}) {
			value := Retained_Operand{mode = .Constant, type = untyped, exact = exact}
			kind := Symbol_Kind.Constant
			if name == example.variable {
				value = {mode = .Variable, type = distinct_type}
				kind = .Variable
			}
			_, add_error := retained_universe_add(data, name, kind, value)
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, distinct_type)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_min_type_nonordered and m3builtin_max_type_nonordered_wrapped.
@(test)
retained_builtin_minmax_rejects_nonordered_type_before_arity :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, basic: target.Basic_Kind, message: string}{
		{.Min, .Bool, "Expected an ordered numeric type to 'min', got 'bool'"},
		{.Max, .Complex64, "Expected an ordered numeric type to 'max', got 'complex64'"},
		{.Min, .Rawptr, "Expected an ordered numeric type to 'min', got 'rawptr'"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, example.basic)
		_, add_error := retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 8})
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_min_string_type and m3builtin_max_string_type_arity_wrapped.
@(test)
retained_builtin_minmax_string_type_checks_arity_first :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, basic: target.Basic_Kind, count: int, is_distinct: bool, message: string}{
		{.Min, .String, 1, false, "Invalid type for 'min', got string"},
		{.Max, .CString16, 1, false, "Invalid type for 'max', got cstring16"},
		{.Max, .CString, 3, true, "If 'max' gets a type, only 1 arguments is allowed, got 3"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		type, _ := retained_typed_basic(f.artifact, example.basic)
		if example.is_distinct {type, _ = artifact_distinct(f.artifact, type)}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		node, _ := syntax.node(input.tree, input.node)
		report: Uncovered_Report
		result, error := retained_builtin_type_limit(input, Builtin_ID(example.kind), &report, node, type, example.count)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 8})
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_min_typed_mismatch and m3builtin_max_typed_mismatch_wrapped.
@(test)
retained_builtin_minmax_reports_first_typed_mismatch :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, first, second: target.Basic_Kind, mismatch_at: int, message: string}{
		{.Min, .I32, .I64, 0, "Mismatched types to 'min', 'i32' vs 'i64'"},
		{.Max, .String, .CString, 1, "Mismatched types to 'max', 'string' vs 'cstring'"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		first, _ := retained_typed_basic(f.artifact, example.first)
		second, _ := retained_typed_basic(f.artifact, example.second)
		for name, i in ([?]string{"x", "y", "z"}) {
			type := first
			if i > example.mismatch_at {type = second}
			_, add_error := retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			start := u64(2 + 2 * example.mismatch_at)
			testing.expect_value(t, messages[0].primary, source.Span{1, start, start + 1})
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_minmax_mixed_mismatch and m3builtin_minmax_mixed_mismatch_wrapped.
@(test)
retained_builtin_ordered_reports_converted_untyped_mismatch :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, untyped_at, mismatch_at: int, message: string}{
		{.Min, 1, 1, "Mismatched types to 'min', 'i32' vs 'i64'"},
		{.Max, 0, 1, "Mismatched types to 'max', 'i32' vs 'i64'"},
		{.Clamp, 1, 0, "Mismatched types to 'clamp', 'i32', 'i32', 'i64'"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		first, _ := retained_typed_basic(f.artifact, .I32)
		last, _ := retained_typed_basic(f.artifact, .I64)
		untyped_kind := Retained_Untyped_Kind.Integer
		constant := exact_test_int("1")
		if example.kind == .Max {
			untyped_kind = .Float
			constant = {kind = .Float, components = {{kind = .Float, float = 1}, {}, {}, {}}}
		}
		untyped, _ := retained_untyped_basic(f.artifact, untyped_kind)
		one, _ := retained_store_exact(data, 0, constant)
		for name, i in ([?]string{"x", "y", "z"}) {
			kind, mode, type, exact := Symbol_Kind.Variable, Addressing_Mode.Variable, first, Exact_ID(0)
			if i == 2 {type = last}
			if i == example.untyped_at {kind, mode, type, exact = .Constant, .Constant, untyped, one}
			_, error := retained_universe_add(data, name, kind, {mode = mode, type = type, exact = exact})
			if !testing.expect_value(t, error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				start := u64(2 + 2 * example.mismatch_at)
				expected := source.Span{1, start, start + 1}
				if example.kind == .Clamp {expected = {1, 0, 8}}
				testing.expect_value(t, messages[0].primary, expected)
			}
		}

		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_minmax_truncation and m3builtin_minmax_truncation_wrapped.
@(test)
retained_builtin_ordered_reports_rational_truncation :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: Builtin_Kind, untyped_at: int, mismatch: bool}{
		{.Min, 1, false}, {.Max, 0, false}, {.Clamp, 1, false}, {.Min, 1, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		other, _ := retained_typed_basic(f.artifact, .I64)
		untyped, _ := retained_untyped_basic(f.artifact, .Float)
		fraction, _ := retained_store_exact(data, 0, Exact_Value{
			kind = .Rational, components = {{kind = .Rational, text = "6/5"}, {}, {}, {}},
		})
		for name, i in ([?]string{"x", "y", "z"}) {
			kind, mode, type, exact := Symbol_Kind.Variable, Addressing_Mode.Variable, integer, Exact_ID(0)
			if i == 2 && example.mismatch {type = other}
			if i == example.untyped_at {kind, mode, type, exact = .Constant, .Constant, untyped, fraction}
			_, error := retained_universe_add(data, name, kind, {mode = mode, type = type, exact = exact})
			if !testing.expect_value(t, error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(example.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				name := "x" if example.untyped_at == 0 else "y"
				want := "'x' truncated to 'i32', got 6.0/5" if name == "x" else "'y' truncated to 'i32', got 6.0/5"
				testing.expect_value(t, messages[0].message, want)
				start := u64(2 + 2 * example.untyped_at)
				testing.expect_value(t, messages[0].primary, source.Span{1, start, start + 1})
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_ordered_truncation_preserves_wrapper :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_minmax_test_make(t, &f) {return}
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	snapshot, snapshot_error := source.create_snapshot(1, "input", "L(x,(y),z)", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	f.snapshot = snapshot
	tokens := [11]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .Identifier, span = {1, 2, 3}, origin = 2}, {kind = .Comma, span = {1, 3, 4}, origin = 3},
		{kind = .Open_Paren, span = {1, 4, 5}, origin = 4}, {kind = .Identifier, span = {1, 5, 6}, origin = 5},
		{kind = .Close_Paren, span = {1, 6, 7}, origin = 6}, {kind = .Comma, span = {1, 7, 8}, origin = 7},
		{kind = .Identifier, span = {1, 8, 9}, origin = 8}, {kind = .Close_Paren, span = {1, 9, 10}, origin = 9},
		{kind = .EOF, span = {1, 10, 10}, origin = 10},
	}
	nodes := [8]syntax.Node{
		{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 10}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Parenthesized_Expression, parent = 4, span = {1, 4, 7}, tokens = {4, 7}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 8, 9}, tokens = {8, 9}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	f.tree = tree
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	untyped, _ := retained_untyped_basic(f.artifact, .Float)
	fraction, _ := retained_store_exact(data, 0, Exact_Value{
		kind = .Rational, components = {{kind = .Rational, text = "6/5"}, {}, {}, {}},
	})
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
	_, _ = retained_universe_add(data, "y", .Constant, {mode = .Constant, type = untyped, exact = fraction})
	_, _ = retained_universe_add(data, "z", .Variable, {mode = .Variable, type = integer})
	messages: [1]diagnostic.Message
	text: [96]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := retained_builtin_test_input(&f)
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Min), &report)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "'(y)' truncated to 'i32', got 6.0/5")
			testing.expect_value(t, messages[0].primary, source.Span{1, 4, 7})
		}
	}
	untyped_string, _ := retained_untyped_basic(f.artifact, .String)
	string_value, _ := retained_store_exact(data, 0, exact_string("hello"))
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	operand := Retained_Operand{mode = .Constant, type = untyped_string, exact = string_value, provenance = {6, {1, 4, 7}}}
	node, _ := syntax.node(input.tree, input.node)
	result, error = retained_builtin_ordered_invalid_conversion(input, Builtin_ID(Builtin_Kind.Min), &report, node, operand, integer)
	if testing.expect_value(t, error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Cannot convert '(y)' to 'i32' from 'untyped string', got \"hello\"")
			testing.expect_value(t, messages[0].primary, source.Span{1, 4, 7})
		}
	}
}

// Reference: m3builtin_clamp_typed_mismatch and m3builtin_clamp_typed_mismatch_wrapped.
@(test)
retained_builtin_clamp_reports_all_typed_mismatches :: proc(t: ^testing.T) {
	for example in ([?]struct {first, second: target.Basic_Kind, mismatch_at: int, message: string}{
		{.I32, .I64, 2, "Mismatched types to 'clamp', 'i32', 'i32', 'i64'"},
		{.String, .CString, 1, "Mismatched types to 'clamp', 'string', 'cstring', 'string'"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		first, _ := retained_typed_basic(f.artifact, example.first)
		second, _ := retained_typed_basic(f.artifact, example.second)
		for name, i in ([?]string{"x", "y", "z"}) {
			type := first
			if i == example.mismatch_at {type = second}
			_, add_error := retained_universe_add(data, name, .Variable, {mode = .Variable, type = type})
			if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		}
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Clamp), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 0, 8})
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_ordered_enum_values and m3builtin_ordered_enum_values_wrapped.
@(test)
retained_builtin_ordered_enum_values :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Min, .Max, .Clamp}) {
		for runtime in ([2]bool{false, true}) {
			f: Retained_Builtin_Test
			if !retained_builtin_minmax_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
			data := (^Retained_Checker_Data)(f.checker)
			input := retained_builtin_test_input(&f)
			members, _ := artifact_scope(f.artifact, f.scope, .Block)
			base, _ := retained_typed_basic(f.artifact, .I32)
			enum_type, _ := retained_enum_type(f.artifact, members, base, input.description)
			_, _ = retained_enum_add(f.artifact, enum_type, 0, "A", exact_test_int("-4"), false, {}, input.description, input.scratch)
			_, _ = retained_enum_add(f.artifact, enum_type, 0, "B", exact_test_int("7"), false, {}, input.description, input.scratch)
			_ = retained_enum_finish(f.artifact, enum_type)
			named, _ := artifact_distinct(f.artifact, enum_type)
			low, _ := retained_store_exact(data, 0, exact_test_int("-4"))
			high, _ := retained_store_exact(data, 0, exact_test_int("7"))
			for name, i in ([?]string{"x", "y", "z"}) {
				exact := low if i == 0 else high
				mode := Addressing_Mode.Constant
				symbol_kind := Symbol_Kind.Constant
				if runtime && i == 0 {mode, symbol_kind, exact = .Variable, .Variable, 0}
				_, add_error := retained_universe_add(data, name, symbol_kind, {mode = mode, type = named, exact = exact})
				if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
			}
			report: Uncovered_Report
			result, error := check_retained_builtin(input, Builtin_ID(kind), &report)
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.type, named)
				if runtime {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
				} else {
					testing.expect_value(t, result.mode, Addressing_Mode.Constant)
					testing.expect_value(t, result.exact, low if kind == .Min else high)
				}
			}
			retained_builtin_test_destroy(&f)
		}
	}
}

// Reference: m3builtin_min_single.
@(test)
retained_builtin_min_single_reports_call :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(1)", .Integer) {return}
	input := retained_builtin_test_input(&f)
	spelling := "L(1)"
	input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
	messages: [1]diagnostic.Message
	text: [192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Min), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Too few arguments for 'min', two or more are required")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
	}
}
