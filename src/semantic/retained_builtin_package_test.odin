package semantic

import "../diagnostic"
import "core:testing"

// Reference: m3builtin_package_imported and m3builtin_package_imported_wrapped.
@(test)
retained_builtin_package_inventory_is_explicit :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, known, invalid_name, expected: bool, error: Error}{
		{"actual_name", true, false, true, .None},
		{"runtime", true, false, true, .None},
		{"nickname", true, false, false, .None},
		{"intrinsics", true, false, false, .None},
		{"actual_name", false, false, false, .Uncovered_Construct},
		{"missing", false, false, false, .Uncovered_Construct},
		{"actual_name", true, true, false, .Uncovered_Construct},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string(example.name))
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		names := [?]string{"p", "runtime", "actual_name", "actual_name"}
		if example.invalid_name {names[3] = ""}
		input := retained_builtin_test_input(&f)
		input.package_inventory = {selected_graph_complete = example.known, names = names[:]}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Is_Package_Imported), &report)
		if testing.expect_value(t, error, example.error) && error == .None {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			basic, basic_error := retained_basic_info(f.artifact, result.type)
			testing.expect_value(t, basic_error, Error.None)
			testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.expected)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_package_imported_invalid and m3builtin_package_imported_invalid_wrapped.
@(test)
retained_builtin_package_checks_argument_before_inventory :: proc(t: ^testing.T) {
	for example in ([?]struct {string_type, constant, wide: bool}{
		{false, true, false}, {true, false, false}, {true, true, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_typed_basic(f.artifact, .Int)
		if example.string_type {type, _ = retained_typed_basic(f.artifact, .String)}
		if example.wide {type, _ = retained_typed_basic(f.artifact, .String16)}
		operand := Retained_Operand{mode = .Value, type = type}
		kind := Symbol_Kind.Variable
		if example.constant {
			kind, operand.mode = .Constant, .Constant
			value := exact_bool(true)
			if example.wide {value = {kind = .String16, string_value = "p\x00"}}
			if !example.string_type {value = {kind = .Integer, components = {{kind = .Integer, text = "42"}, {}, {}, {}}}}
			operand.exact, _ = retained_store_exact(data, 0, value)
		}
		_, _ = retained_universe_add(data, "x", kind, operand)
		messages: [2]diagnostic.Message
		text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := retained_builtin_test_input(&f)
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Is_Package_Imported), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			if testing.expect(t, result.exact != 0) {
				testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, false)
			}
			count := 0 if example.wide else 1
			if testing.expect_value(t, sink.message_count, count) && count == 1 {
				testing.expect_value(t, messages[0].message, "Expected a constant string for 'is_package_imported'")
				testing.expect_value(t, messages[0].primary.start, u64(2))
				testing.expect_value(t, messages[0].primary.end, u64(3))
				input.diagnostics = nil
				_, no_sink := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Is_Package_Imported), &report)
				testing.expect_value(t, no_sink, Error.Uncovered_Construct)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}
