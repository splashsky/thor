package semantic

import "../target"
import "../syntax"
import "../source"
import "core:testing"

// Reference: m3expr_anyint_variadic.
@(test)
retained_variadic_any_int_matches_only_proven_conversions :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, literal, different, variadic, any_int: bool}{
		{"f(x)", false, false, true, true}, {"f(1)", true, false, true, true},
		{"f(x)", false, true, true, true}, {"f(x)", false, true, false, true},
		{"f(x)", false, true, false, false}, {"f(x)", false, true, true, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, example.text, .Integer if example.literal else .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}

		// Reference: m3expr_anyint_runtime.
		@(test)
		retained_named_any_int_checks_runtime_conversion :: proc(t: ^testing.T) {
			for variadic in ([2]bool{false, true}) {
				f: Retained_Builtin_Test
				if !retained_builtin_test_make(t, &f, "f()", .Identifier) {retained_builtin_test_destroy(&f); return}
				syntax.destroy_tree(&f.tree)
				source.destroy_snapshot(&f.snapshot)
				f.snapshot, _ = source.create_snapshot(1, "input", "f(n=x)", context.allocator)
				tokens := [?]syntax.Token{
					{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
					{kind = .Identifier, span = {1, 2, 3}}, {kind = .Assign, span = {1, 3, 4}},
					{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Paren, span = {1, 5, 6}},
					{kind = .EOF, span = {1, 6, 6}},
				}
				nodes := [?]syntax.Node{
					{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
					{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
					{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
					{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
					{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
					{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
					{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
					{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
				}
				f.tree, _ = syntax.create_tree(f.snapshot, tokens[:], nodes[:], context.allocator)
				universe, _ := artifact_scope(f.artifact, 0, .Universe)
				f.scope, _ = artifact_scope(f.artifact, universe, .Package)
				testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
				integer, _ := retained_typed_basic(f.artifact, .I8)
				other, _ := retained_typed_basic(f.artifact, .I16)
				params, _ := artifact_scope(f.artifact, f.scope, .Block)
				results, _ := artifact_scope(f.artifact, f.scope, .Block)
				_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {}, true)
				if variadic {
					slice, _ := artifact_slice(f.artifact, integer)
					_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
				}
				procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1 if variadic else -1)
				data := (^Retained_Checker_Data)(f.checker)
				_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
				_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = other})
				report: Uncovered_Report
				value, error := check_retained_expression(retained_builtin_test_input(&f), &report)
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, value.mode, Addressing_Mode.No_Value)
				retained_builtin_test_destroy(&f)
			}
		}

		@(test)
		retained_any_int_rejects_noninteger_and_enum_destination :: proc(t: ^testing.T) {
			f: Retained_Builtin_Test
			if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
			defer retained_builtin_test_destroy(&f)
			integer, _ := retained_typed_basic(f.artifact, .I8)
			other, _ := retained_typed_basic(f.artifact, .I16)
			boolean, _ := retained_typed_basic(f.artifact, .Bool)
			members, _ := artifact_scope(f.artifact, 0, .Block)
			enumeration, _ := retained_enum_type(f.artifact, members, integer, target.windows_amd64())
			input := retained_builtin_test_input(&f)
			for example in ([?]struct {source, destination: Type_ID, any_int, expected: bool}{
				{other, integer, true, true}, {enumeration, integer, true, true},
				{boolean, integer, true, false}, {other, enumeration, true, false},
				{other, integer, false, false},
			}) {
				matches, error := retained_call_argument_matches(input, {mode = .Value, type = example.source}, example.destination, example.any_int)
				testing.expect_value(t, error, Error.None)
				testing.expect_value(t, matches, example.expected)
			}
			data := (^Retained_Checker_Data)(f.checker)
			exact, _ := retained_store_exact(data, 0, exact_test_int("127"))
			matches, error := retained_call_argument_matches(input, {mode = .Constant, type = enumeration, exact = exact}, integer, true)
			testing.expect_value(t, error, Error.None)
			testing.expect(t, matches)
			exact, _ = retained_store_exact(data, 0, exact_test_int("128"))
			matches, error = retained_call_argument_matches(input, {mode = .Constant, type = enumeration, exact = exact}, integer, true)
			testing.expect_value(t, error, Error.None)
			testing.expect(t, !matches)
		}

		// Reference: m3expr_anyint_constant.
		@(test)
		retained_any_int_checks_typed_constant_range :: proc(t: ^testing.T) {
			for example in ([?]struct {text: string, accepted, variadic: bool}{
				{"127", true, false}, {"-128", true, true},
				{"128", false, false}, {"-129", false, true},
			}) {
				f: Retained_Builtin_Test
				if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
				universe, _ := artifact_scope(f.artifact, 0, .Universe)
				f.scope, _ = artifact_scope(f.artifact, universe, .Package)
				testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
				integer, _ := retained_typed_basic(f.artifact, .I8)
				other, _ := retained_typed_basic(f.artifact, .I16)
				params, _ := artifact_scope(f.artifact, f.scope, .Block)
				results, _ := artifact_scope(f.artifact, f.scope, .Block)
				_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {}, true)
				if example.variadic {
					slice, _ := artifact_slice(f.artifact, integer)
					_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})
				}
				procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1 if example.variadic else -1)
				data := (^Retained_Checker_Data)(f.checker)
				_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
				exact, _ := retained_store_exact(data, 0, exact_test_int(example.text))
				_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = other, exact = exact})
				report: Uncovered_Report
				value, error := check_retained_expression(retained_builtin_test_input(&f), &report)
				if example.accepted {
					testing.expect_value(t, error, Error.None)
					testing.expect_value(t, value.mode, Addressing_Mode.No_Value)
				} else {
					testing.expect_value(t, error, Error.Uncovered_Construct)
				}
				retained_builtin_test_destroy(&f)
			}
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		other, _ := retained_typed_basic(f.artifact, .I8)
		slice, _ := artifact_slice(f.artifact, integer)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		_ = retained_proc_add(f.artifact, params, results, false, "n", integer, {}, example.any_int)
		if example.variadic {_ = retained_proc_add(f.artifact, params, results, false, "items", slice, {})}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless", 1 if example.variadic else -1)
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "x", .Variable, {
			mode = .Variable, type = other if example.different else integer,
		})
		report: Uncovered_Report
		input := retained_builtin_test_input(&f)
		spelling := example.text
		input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
		result, error := check_retained_expression(input, &report)
		if example.different && !example.any_int {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
		}
		retained_builtin_test_destroy(&f)
	}
}
