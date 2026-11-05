package semantic

import "../syntax"
import "../source"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3expr_diverging_calls.
@(test)
retained_diverging_call_records_checked_termination :: proc(t: ^testing.T) {
	for diverging in ([?]bool{false, true}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless", diverging = diverging)
		testing.expect_value(t, procedure_error, Error.None)
		data := (^Retained_Checker_Data)(f.checker)
		_, add_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		testing.expect_value(t, add_error, Error.None)
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
		testing.expect_value(t, result.diverges, diverging)
		if diverging {
			integer, _ := retained_typed_basic(f.artifact, .Int)
			_, add_result_error := artifact_symbol(f.artifact, "unexpected", results, .Variable, integer, false, {})
			testing.expect_value(t, add_result_error, Error.None)
			_, stale_error := check_retained_expression(retained_builtin_test_input(&f), &report)
			testing.expect_value(t, stale_error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_diverging_calls.
@(test)
retained_builtin_call_records_checked_termination :: proc(t: ^testing.T) {
	for kind in ([?]Builtin_Kind{.Unreachable, .Intrinsic_Trap}) {
		for with_argument in ([?]bool{false, true}) {
			f: Retained_Builtin_Test
			text := "u(x)" if with_argument else "u()"
			if !retained_builtin_test_make(t, &f, text, .Identifier) {
				retained_builtin_test_destroy(&f)
				return
			}
			universe, _ := artifact_scope(f.artifact, 0, .Universe)
			f.scope, _ = artifact_scope(f.artifact, universe, .Package)
			testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
			data := (^Retained_Checker_Data)(f.checker)
			_, binding_error := retained_universe_add(data, "u", .Builtin, {mode = .Builtin, builtin = Builtin_ID(kind)})
			testing.expect_value(t, binding_error, Error.None)
			messages: [1]diagnostic.Message
			text_buffer: [128]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
			input := retained_builtin_test_input(&f)
			input.diagnostics = &sink
			report: Uncovered_Report
			result, error := check_retained_expression(input, &report)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.diverges, !with_argument)
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid if with_argument else Addressing_Mode.No_Value)
			testing.expect_value(t, sink.message_count, 1 if with_argument else 0)
			retained_builtin_test_destroy(&f)
		}
	}
}

@(test)
retained_wrapped_call_preserves_checked_termination :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "u()", .Identifier) {
		retained_builtin_test_destroy(&f)
		return
	}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	_, binding_error := retained_universe_add((^Retained_Checker_Data)(f.checker), "u", .Builtin, {
		mode = .Builtin, builtin = Builtin_ID(Builtin_Kind.Unreachable),
	})
	testing.expect_value(t, binding_error, Error.None)
	snapshot, source_error := source.create_snapshot(2, "input", "(u())", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Paren, span = {2, 0, 1}}, {kind = .Identifier, span = {2, 1, 2}},
		{kind = .Open_Paren, span = {2, 2, 3}}, {kind = .Close_Paren, span = {2, 3, 4}},
		{kind = .Close_Paren, span = {2, 4, 5}}, {kind = .EOF, span = {2, 5, 5}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 5}, tokens = {0, 6}},
		{kind = .Parenthesized_Expression, parent = 1, span = {2, 0, 5}, tokens = {0, 5}},
		{kind = .Call_Expression, parent = 2, span = {2, 1, 4}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 3, span = {2, 1, 2}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 3, span = {2, 2, 4}, tokens = {2, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	input := retained_builtin_test_input(&f)
	input.tree, input.snapshot = tree, snapshot
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
	testing.expect_value(t, result.diverges, true)
	testing.expect_value(t, result.intrinsic_effect, Retained_Intrinsic_Effect.Unreachable)
	callee_snapshot, callee_source_error := source.create_snapshot(3, "input", "(u)()", context.allocator)
	if !testing.expect_value(t, callee_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&callee_snapshot)
	callee_tokens := [?]syntax.Token{
		{kind = .Open_Paren, span = {3, 0, 1}}, {kind = .Identifier, span = {3, 1, 2}},
		{kind = .Close_Paren, span = {3, 2, 3}}, {kind = .Open_Paren, span = {3, 3, 4}},
		{kind = .Close_Paren, span = {3, 4, 5}}, {kind = .EOF, span = {3, 5, 5}},
	}
	callee_nodes := [?]syntax.Node{
		{kind = .File, span = {3, 0, 5}, tokens = {0, 6}},
		{kind = .Call_Expression, parent = 1, span = {3, 0, 5}, tokens = {0, 5}},
		{kind = .Parenthesized_Expression, parent = 2, span = {3, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 3, span = {3, 1, 2}, tokens = {1, 2}},
		{kind = .Argument_List, parent = 2, span = {3, 3, 5}, tokens = {3, 5}},
	}
	callee_tree, callee_tree_error := syntax.create_tree(callee_snapshot, callee_tokens[:], callee_nodes[:], context.allocator)
	if !testing.expect_value(t, callee_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&callee_tree)
	input.tree, input.snapshot = callee_tree, callee_snapshot
	result, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.No_Value)
	testing.expect_value(t, result.diverges, true)
}

@(test)
retained_optional_call_retains_result_mode :: proc(t: ^testing.T) {
	for optional in ([?]Retained_Proc_Optional{.None, .Boolean}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		_ = retained_proc_add(f.artifact, params, results, true, "", integer, {})
		_ = retained_proc_add(f.artifact, params, results, true, "", boolean, {})
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless", optional = optional)
		testing.expect_value(t, procedure_error, Error.None)
		data := (^Retained_Checker_Data)(f.checker)
		_, add_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		testing.expect_value(t, add_error, Error.None)
		report: Uncovered_Report
		result, error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if optional == .None {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Optional_Ok)
			testing.expect_value(t, result.type, integer)
			testing.expect(t, result.optional_results != 0)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_variadic_unspread.
@(test)
retained_variadic_call_does_not_match_fixed_slice_parameter :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	if !retained_builtin_test_make(t, &f, "f(x)", .Identifier) {
		retained_builtin_test_destroy(&f)
		return
	}
	defer retained_builtin_test_destroy(&f)
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
	integer, _ := retained_typed_basic(f.artifact, .Int)
	slice, slice_error := artifact_slice(f.artifact, integer)
	if !testing.expect_value(t, slice_error, Error.None) {return}
	if !testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "items", slice, {}), Error.None) {return}
	procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless", 0)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	data := (^Retained_Checker_Data)(f.checker)
	_, function_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
	_, argument_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = slice})
	if !testing.expect_value(t, function_error, Error.None) ||
	   !testing.expect_value(t, argument_error, Error.None) {return}
	report: Uncovered_Report
	_, error := check_retained_expression(retained_builtin_test_input(&f), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_total, u64(1))
}

// Reference: m3expr_procedure_calls.
@(test)
retained_named_procedure_arguments :: proc(t: ^testing.T) {
	for example in ([?]struct {text: string, covered, mixed: bool}{
		{"f(y=b,x=a)", true, false},
		{"f(a,y=b)", true, true},
		{"f(y=b,y=a)", false, false},
		{"f(z=b,x=a)", false, false},
		{"f(y=a,x=b)", false, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.snapshot = snapshot
		tokens := [11]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .Assign, span = {1, 3, 4}, origin = 3},
			{kind = .Identifier, span = {1, 4, 5}, origin = 4},
			{kind = .Comma, span = {1, 5, 6}, origin = 5},
			{kind = .Identifier, span = {1, 6, 7}, origin = 6},
			{kind = .Assign, span = {1, 7, 8}, origin = 7},
			{kind = .Identifier, span = {1, 8, 9}, origin = 8},
			{kind = .Close_Paren, span = {1, 9, 10}, origin = 9},
			{kind = .EOF, span = {1, 10, 10}, origin = 10},
		}
		nodes := [12]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 10}, tokens = {1, 10}},
			{kind = .Named_Argument, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Operator, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Named_Argument, parent = 4, span = {1, 6, 9}, tokens = {6, 9}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 6, 7}, tokens = {6, 7}},
			{kind = .Operator, parent = 9, span = {1, 7, 8}, tokens = {7, 8}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 8, 9}, tokens = {8, 9}},
		}
		token_count, node_count := len(tokens), len(nodes)
		if example.mixed {
			tokens = [11]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}},
				{kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
				{kind = .Identifier, span = {1, 2, 3}, origin = 2},
				{kind = .Comma, span = {1, 3, 4}, origin = 3},
				{kind = .Identifier, span = {1, 4, 5}, origin = 4},
				{kind = .Assign, span = {1, 5, 6}, origin = 5},
				{kind = .Identifier, span = {1, 6, 7}, origin = 6},
				{kind = .Close_Paren, span = {1, 7, 8}, origin = 7},
				{kind = .EOF, span = {1, 8, 8}, origin = 8},
				{}, {},
			}
			nodes = [12]syntax.Node{
				{kind = .File, span = {1, 0, 8}, tokens = {0, 9}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 8}, tokens = {0, 8}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 8}, tokens = {1, 8}},
				{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
				{kind = .Named_Argument, parent = 4, span = {1, 4, 7}, tokens = {4, 7}},
				{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
				{kind = .Operator, parent = 6, span = {1, 5, 6}, tokens = {5, 6}},
				{kind = .Identifier_Expression, parent = 6, span = {1, 6, 7}, tokens = {6, 7}},
				{}, {}, {},
			}
			token_count, node_count = 9, 9
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.tree = tree
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
		integer, _ := retained_typed_basic(f.artifact, .I32)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", integer, {}), Error.None)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "y", boolean, {}), Error.None)
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, _ = retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		_, _ = retained_universe_add(data, "a", .Variable, {mode = .Variable, type = integer})
		_, _ = retained_universe_add(data, "b", .Variable, {mode = .Variable, type = boolean})
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, integer)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		if example.text == "f(y=b,y=a)" || example.text == "f(z=b,x=a)" {
			messages: [2]diagnostic.Message
			text: [256]u8
			sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
			input.diagnostics = &sink
			value, binding_error := check_retained_expression(input, &report)
			testing.expect_value(t, binding_error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 2) {
				if example.text == "f(y=b,y=a)" {
					testing.expect_value(t, messages[0].message, "Parameter 'x' of type 'i32' is missing in procedure call")
					testing.expect_value(t, messages[1].message, "Duplicate parameter 'y' in procedure call")
					testing.expect_value(t, messages[1].primary, source.Span{1, 6, 9})
				} else {
					testing.expect_value(t, messages[0].message, "Parameter 'y' of type 'bool' is missing in procedure call")
					testing.expect_value(t, messages[1].message, "No parameter named 'z' for this procedure type")
					testing.expect_value(t, messages[1].primary, source.Span{1, 2, 5})
				}
				testing.expect_value(t, messages[0].primary, source.Span{1, 0, 10})
			}
			sink.message_count, sink.text_count = 0, 0
			sink.messages = messages[:1]
			_, capacity_error := check_retained_expression(input, &report)
			testing.expect_value(t, capacity_error, Error.Exhausted)
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, sink.text_count, 0)
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_procedure_calls and m3expr_multi_return_calls.
@(test)
retained_simple_procedure_calls :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		parameters, results: int,
		argument_boolean: bool,
		untyped_integer: bool,
		overflow: bool,
		convention: string,
		covered: bool,
		mode: Addressing_Mode,
	}{
		{"f(x)", 1, 1, false, false, false, "contextless", true, .Value},
		{"f(x)", 1, 1, false, true, false, "contextless", true, .Value},
		{"f(x)", 1, 1, false, true, true, "contextless", false, .Invalid},
		{"f()", 0, 1, false, false, false, "contextless", true, .Value},
		{"f()", 0, 1, false, false, false, "c", true, .Value},
		{"f()", 0, 0, false, false, false, "contextless", true, .No_Value},
		{"f()", 0, 2, false, false, false, "contextless", true, .Value},
		{"f(y)", 1, 1, true, false, false, "contextless", false, .Invalid},
		{"f()", 1, 1, false, false, false, "contextless", false, .Invalid},
		{"f()", 0, 1, false, false, false, "odin", false, .Invalid},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, example.text, .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		f.scope, _ = artifact_scope(f.artifact, universe, .Package)
		params, _ := artifact_scope(f.artifact, f.scope, .Block)
		results, _ := artifact_scope(f.artifact, f.scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, description, {}), Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		integer, _ := retained_typed_basic(f.artifact, .I32)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		parameter_type := integer
		if example.overflow {parameter_type, _ = retained_typed_basic(f.artifact, .I8)}
		for _ in 0..<example.parameters {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, false, "x", parameter_type, {}), Error.None)
		}
		for i in 0..<example.results {
			name, result_type := "", integer
			if example.results == 2 {
				name = "first" if i == 0 else "second"
				if i == 1 {result_type = boolean}
			}
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, name, result_type, {}), Error.None)
		}
		procedure, procedure_error := retained_proc_type(f.artifact, params, results, example.convention)
		if !testing.expect_value(t, procedure_error, Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		data := (^Retained_Checker_Data)(f.checker)
		_, function_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		testing.expect_value(t, function_error, Error.None)
		arg_name, arg_type := "x", integer
		if example.argument_boolean {arg_name, arg_type = "y", boolean}
		arg := Retained_Operand{mode = .Variable, type = arg_type}
		arg_kind := Symbol_Kind.Variable
		if example.untyped_integer {
			arg.type, _ = retained_untyped_basic(f.artifact, .Integer)
			buffer: [32]u8
			exact_value, _ := exact_rune(256 if example.overflow else 42, buffer[:])
			arg.exact, _ = retained_store_exact(data, 0, exact_value)
			arg.mode, arg_kind = .Constant, .Constant
		}
		_, binding_error := retained_universe_add(data, arg_name, arg_kind, arg)
		testing.expect_value(t, binding_error, Error.None)
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.covered {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, example.mode)
			if example.mode == .Value && example.results == 1 {testing.expect_value(t, result.type, integer)}
			if example.results == 2 {
				count, count_error := tuple_count(f.artifact, result.type)
				testing.expect_value(t, count_error, Error.None)
				testing.expect_value(t, count, 2)
				for index in 0..<count {
					element, element_error := tuple_element(f.artifact, result.type, index)
					testing.expect_value(t, element_error, Error.None)
					testing.expect_value(t, element, integer if index == 0 else boolean)
					name: [6]u8
					length, name_error := tuple_element_name(f.artifact, result.type, index, name[:])
					testing.expect_value(t, name_error, Error.None)
					testing.expect_value(t, string(name[:length]), "first" if index == 0 else "second")
				}
			}
			testing.expect_value(t, result.provenance.id, syntax.Node_ID(2))
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
