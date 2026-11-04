package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(private="package")
Retained_Builtin_Test :: struct {
	snapshot: source.Snapshot,
	tree: syntax.Tree,
	artifact: Artifact,
	checker: Retained_Checker,
	scope: Scope_ID,
}

@(private="package")
retained_builtin_test_destroy :: proc(f: ^Retained_Builtin_Test) {
	destroy_retained_checker(&f.checker)
	destroy_artifact(&f.artifact)
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
}

@(private="package")
retained_builtin_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test, text: string, arg_kind: type_of((syntax.Token{}).kind), callee_end: u64 = 1) -> bool {
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return false}
	f.snapshot = snapshot
	end := u64(len(text))
	has_arg := end > callee_end + 2
	tokens := [5]syntax.Token{
		{kind = .Identifier, span = {1, 0, callee_end}},
		{kind = .Open_Paren, span = {1, callee_end, callee_end + 1}, origin = 1},
		{kind = arg_kind, span = {1, callee_end + 1, end - 1}, origin = 2},
		{kind = .Close_Paren, span = {1, end - 1, end}, origin = 3},
		{kind = .EOF, span = {1, end, end}, origin = 4},
	}
	nodes := [5]syntax.Node{
		{kind = .File, span = {1, 0, end}, tokens = {0, 5}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 4}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, callee_end}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, callee_end, end}, tokens = {1, 4}},
		{kind = .Literal_Expression, parent = 4, span = {1, callee_end + 1, end - 1}, tokens = {2, 3}},
	}
	if arg_kind == .Identifier {nodes[4].kind = .Identifier_Expression}
	token_count, node_count := 5, 5
	if !has_arg {
		tokens[2] = {kind = .Close_Paren, span = {1, end - 1, end}, origin = 2}
		tokens[3] = {kind = .EOF, span = {1, end, end}, origin = 3}
		nodes[0].tokens.end = 4
		nodes[1].tokens.end = 3
		nodes[3].tokens.end = 3
		token_count, node_count = 4, 4
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return false}
	f.tree = tree
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return false}
	f.artifact = artifact
	scope, scope_error := artifact_scope(artifact, 0, .Package)
	if !testing.expect_value(t, scope_error, Error.None) {return false}
	f.scope = scope
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return false}
	f.checker = checker
	return true
}

@(private="package")
retained_builtin_test_input :: proc(f: ^Retained_Builtin_Test) -> Retained_Check_Input {
	return {
		checker = f.checker, tree = f.tree, scope = f.scope, node = 2,
		snapshot = f.snapshot, description = target.windows_amd64(), scratch = context.allocator,
	}
}

// Reference: m3builtin_size_pointer_warning and its promoted variant.
@(test)
retained_builtin_pointer_size_warning_and_wrapped_address :: proc(t: ^testing.T) {
	text := "L(&x) L((&x)) L(&_)"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .And, span = {1, 2, 3}, origin = 2}, {kind = .Identifier, span = {1, 3, 4}, origin = 3},
		{kind = .Close_Paren, span = {1, 4, 5}, origin = 4},
		{kind = .Identifier, span = {1, 6, 7}, origin = 5}, {kind = .Open_Paren, span = {1, 7, 8}, origin = 6},
		{kind = .Open_Paren, span = {1, 8, 9}, origin = 7}, {kind = .And, span = {1, 9, 10}, origin = 8},
		{kind = .Identifier, span = {1, 10, 11}, origin = 9}, {kind = .Close_Paren, span = {1, 11, 12}, origin = 10},
		{kind = .Close_Paren, span = {1, 12, 13}, origin = 11},
		{kind = .Identifier, span = {1, 14, 15}, origin = 12}, {kind = .Open_Paren, span = {1, 15, 16}, origin = 13},
		{kind = .And, span = {1, 16, 17}, origin = 14}, {kind = .Identifier, span = {1, 17, 18}, origin = 15},
		{kind = .Close_Paren, span = {1, 18, 19}, origin = 16}, {kind = .EOF, span = {1, 19, 19}, origin = 17},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 19}, tokens = {0, 18}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 5}, tokens = {1, 5}},
		{kind = .Unary_Expression, parent = 4, span = {1, 2, 4}, tokens = {2, 4}},
		{kind = .Operator, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Call_Expression, parent = 1, span = {1, 6, 13}, tokens = {5, 12}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 6, 7}, tokens = {5, 6}},
		{kind = .Argument_List, parent = 8, span = {1, 7, 13}, tokens = {6, 12}},
		{kind = .Parenthesized_Expression, parent = 10, span = {1, 8, 12}, tokens = {7, 11}},
		{kind = .Unary_Expression, parent = 11, span = {1, 9, 11}, tokens = {8, 10}},
		{kind = .Operator, parent = 12, span = {1, 9, 10}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 10, 11}, tokens = {9, 10}},
		{kind = .Call_Expression, parent = 1, span = {1, 14, 19}, tokens = {12, 17}},
		{kind = .Identifier_Expression, parent = 15, span = {1, 14, 15}, tokens = {12, 13}},
		{kind = .Argument_List, parent = 15, span = {1, 15, 19}, tokens = {13, 17}},
		{kind = .Unary_Expression, parent = 17, span = {1, 16, 18}, tokens = {14, 16}},
		{kind = .Operator, parent = 18, span = {1, 16, 17}, tokens = {14, 15}},
		{kind = .Identifier_Expression, parent = 18, span = {1, 17, 18}, tokens = {15, 16}},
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
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	integer, _ := retained_typed_basic(artifact, .I32)
	data := (^Retained_Checker_Data)(checker)
	_, binding_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = integer})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	messages: [2]diagnostic.Message
	notes: [2]string
	buffer: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = universe, snapshot = snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	for item in ([?]struct {node: syntax.Node_ID, warnings: int}{{2, 1}, {8, 0}}) {
		sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
		input.node = item.node
		operand, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Size_Of), &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, operand.mode, Addressing_Mode.Constant)
		testing.expect_value(t, data.values[int(operand.exact) - 1].value.components[0].text, "8")
		if !testing.expect_value(t, sink.message_count, item.warnings) {return}
		if item.warnings == 1 {
			testing.expect_value(t, messages[0].severity, diagnostic.Severity.Warning)
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 4})
			testing.expect_value(t, messages[0].message, "'size_of(&x)' returns the size of a pointer, not the size of x")
			if testing.expect_value(t, len(messages[0].notes), 1) {
				testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Use 'size_of(rawptr)' if you want the size of the pointer")
			}
		}
	}
	input.node = 2
	sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
	_, align_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Align_Of), &report)
	testing.expect_value(t, align_error, Error.None)
	testing.expect_value(t, sink.message_count, 0)
	input.node = 15
	_, invalid_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Size_Of), &report)
	testing.expect_value(t, invalid_error, Error.Uncovered_Construct)
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].severity, diagnostic.Severity.Warning)
		testing.expect_value(t, messages[0].primary, source.Span{1, 16, 18})
		testing.expect_value(t, messages[1].severity, diagnostic.Severity.Error)
		testing.expect_value(t, messages[1].message, "'_' cannot be used as a value")
		testing.expect_value(t, messages[1].primary, source.Span{1, 17, 18})
	}
	input.node = 2
	input.diagnostics = nil
	entries: [1]Builtin_Uncovered
	uncovered := Uncovered_Report{builtins = entries[:]}
	_, no_sink_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Size_Of), &uncovered)
	testing.expect_value(t, no_sink_error, Error.Uncovered_Construct)
}

// Reference: m3builtin_wrapped_type_syntax.
@(test)
retained_builtin_queries_accept_parenthesized_type_syntax :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	syntax.destroy_tree(&f.tree)
	source.destroy_snapshot(&f.snapshot)
	snapshot, snapshot_error := source.create_snapshot(1, "input", "L((^x))", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	f.snapshot = snapshot
	tokens := [8]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
		{kind = .Open_Paren, span = {1, 2, 3}, origin = 2}, {kind = .Xor, span = {1, 3, 4}, origin = 3},
		{kind = .Identifier, span = {1, 4, 5}, origin = 4}, {kind = .Close_Paren, span = {1, 5, 6}, origin = 5},
		{kind = .Close_Paren, span = {1, 6, 7}, origin = 6}, {kind = .EOF, span = {1, 7, 7}, origin = 7},
	}
	nodes := [8]syntax.Node{
		{kind = .File, span = {1, 0, 7}, tokens = {0, 8}},
		{kind = .Call_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 7}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 2, span = {1, 1, 7}, tokens = {1, 7}},
		{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 6}, tokens = {2, 6}},
		{kind = .Pointer_Type, parent = 5, span = {1, 3, 5}, tokens = {3, 5}},
		{kind = .Operator, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 4, 5}, tokens = {4, 5}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	f.tree = tree
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
	f.scope = universe
	data := (^Retained_Checker_Data)(f.checker)
	integer, _ := retained_typed_basic(f.artifact, .I32)
	_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = integer})
	entries: [4]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	input := retained_builtin_test_input(&f)
	type, type_error := retained_builtin_type_argument(input, Builtin_ID(Builtin_Kind.Offset_Of), &report, 5)
	if testing.expect_value(t, type_error, Error.None) {
		info, info_error := type_info(f.artifact, type)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.kind, Type_Kind.Pointer)
		testing.expect_value(t, info.elem_a, integer)
	}
	result, result_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Size_Of), &report)
	if testing.expect_value(t, result_error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "8")
	}
}

// Reference: m3builtin_queries.
@(test)
retained_builtin_queries_fold_array_and_layout :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	element, _ := retained_typed_basic(f.artifact, .U32)
	array, _ := artifact_array(f.artifact, element, 3)
	_, symbol_error := artifact_symbol(f.artifact, "x", f.scope, .Type_Name, array, false, {1, 2, 3})
	if !testing.expect_value(t, symbol_error, Error.None) {return}
	input := retained_builtin_test_input(&f)
	for item in ([?]struct {kind: Builtin_Kind, want: string}{
		{.Len, "3"}, {.Cap, "3"}, {.Size_Of, "12"}, {.Align_Of, "4"},
	}) {
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(item.kind), &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
		basic, basic_error := retained_basic_info(f.artifact, result.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Integer)
		value := (^Retained_Checker_Data)(f.checker).values[int(result.exact) - 1].value
		testing.expect_value(t, value.components[0].text, item.want)
		testing.expect_value(t, report.builtin_total, u64(0))
	}
}

// Reference: m3builtin_queries and m3builtin_len_invalid.
@(test)
retained_builtin_queries_check_literals_and_default_layout :: proc(t: ^testing.T) {
	for item in ([?]struct {text: string, token: type_of((syntax.Token{}).kind), kind: Builtin_Kind, want: string}{
		{"L(\"a\")", .String, .Len, "3"},
		{"L(3)", .Integer, .Size_Of, "8"},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, item.text, item.token) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		input.text_reader = {decode = retained_literal_test_text}
		spelling := item.text
		input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(item.kind), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Constant)
			value := (^Retained_Checker_Data)(f.checker).values[int(result.exact) - 1].value
			testing.expect_value(t, value.components[0].text, item.want)
		}
		retained_builtin_test_destroy(&f)
	}
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(3)", .Integer) {return}
	input := retained_builtin_test_input(&f)
	spelling := "L(3)"
	input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'len' is not supported for 'untyped integer'")
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 4})
	}
}

// Reference: m3builtin_queries.
@(test)
retained_builtin_resolved_call_folds_string_length :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(\"a\\x00b\")", .String) {return}
	universe, scope_error := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return}
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, description, {}), Error.None) {return}
	data := (^Retained_Checker_Data)(f.checker)
	_, binding_error := retained_universe_add(data, "L", .Builtin, {
		mode = .Builtin, builtin = Builtin_ID(Builtin_Kind.Len),
	})
	if !testing.expect_value(t, binding_error, Error.None) {return}
	input := retained_builtin_test_input(&f)
	input.scope = universe
	input.text_reader = {decode = retained_literal_test_text}
	report: Uncovered_Report
	result, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Constant)
	if testing.expect(t, result.exact != 0) {
		value := data.values[int(result.exact) - 1].value
		testing.expect_value(t, value.components[0].text, "3")
	}
	testing.expect_value(t, report.builtin_total, u64(0))
}

// Reference: m3builtin_invalid_operand.
@(test)
retained_builtin_invalid_numeric_operand_fails_closed :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(_)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	for kind in ([?]Builtin_Kind{.Min, .Max, .Real, .Imag, .Jmag, .Kmag, .Abs}) {
		messages: [2]diagnostic.Message
		text: [192]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, error := check_retained_builtin(input, Builtin_ID(kind), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		testing.expect_value(t, report.builtin_total, u64(1))
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "'_' cannot be used as a value")
		}
	}
}

// Reference: m3builtin_arity.
@(test)
retained_builtin_arity_names_the_written_callee :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L()", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Too few arguments for 'L', expected 1, got 0")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 2})
	}
	input.diagnostics = nil
	uncovered: [1]Builtin_Uncovered
	report.builtins = uncovered[:]
	_, no_sink := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Len), &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	testing.expect_value(t, report.builtin_total, u64(1))
}

@(test)
retained_builtin_length_handles_utf16_runtime_and_indirection :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	report: Uncovered_Report
	data := (^Retained_Checker_Data)(f.checker)
	string_type, _ := retained_untyped_basic(f.artifact, .String)
	string16_type, _ := retained_typed_basic(f.artifact, .String16)
	exact, _ := retained_store_exact(data, 0, exact_string("A\U0001f600B"))
	converted, convert_error := retained_convert_to_typed(input, {mode = .Constant, type = string_type, exact = exact}, string16_type)
	if !testing.expect_value(t, convert_error, Error.None) {return}
	result, error := retained_builtin_length(input, Builtin_ID(Builtin_Kind.Len), &report, node, converted)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "4")
	element, _ := retained_typed_basic(f.artifact, .U8)
	array, _ := artifact_array(f.artifact, element, 3)
	pointer, _ := artifact_pointer(f.artifact, array)
	result, error = retained_builtin_length(input, Builtin_ID(Builtin_Kind.Cap), &report, node, {mode = .Variable, type = pointer})
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, "3")
	slice, _ := artifact_slice(f.artifact, element)
	hint, _ := retained_typed_basic(f.artifact, .Uint)
	input.expected_type = hint
	result, error = retained_builtin_length(input, Builtin_ID(Builtin_Kind.Len), &report, node, {mode = .Variable, type = slice})
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	testing.expect_value(t, result.type, hint)
	distinct_type, _ := artifact_distinct(f.artifact, hint)
	input.expected_type = distinct_type
	result, error = retained_builtin_length(input, Builtin_ID(Builtin_Kind.Len), &report, node, {mode = .Variable, type = slice})
	testing.expect_value(t, error, Error.None)
	result_basic, _ := retained_basic_info(f.artifact, result.type)
	testing.expect_value(t, result_basic.typed, target.Basic_Kind.Int)
	dynamic_type, _ := retained_dynamic_array(f.artifact, element)
	map_type, _ := artifact_map(f.artifact, hint, element)
	for domain in ([2]Type_ID{dynamic_type, map_type}) {
		for kind in ([2]Builtin_Kind{.Len, .Cap}) {
			result, error = retained_builtin_length(input, Builtin_ID(kind), &report, node, {mode = .Variable, type = domain})
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
		}

		// Reference: m3builtin_length_composites.
		@(test)
		retained_builtin_length_handles_composite_forms :: proc(t: ^testing.T) {
			f: Retained_Builtin_Test
			defer retained_builtin_test_destroy(&f)
			if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
			input := retained_builtin_test_input(&f)
			node, _ := syntax.node(f.tree, input.node)
			data := (^Retained_Checker_Data)(f.checker)
			element, _ := retained_typed_basic(f.artifact, .U8)
			simd, _ := retained_simd_type(f.artifact, element, 4)
			fixed_dynamic, _ := retained_fixed_dynamic_array(f.artifact, element, 7)
			enum_members, _ := artifact_scope(f.artifact, 0, .Block)
			index, _ := retained_enum_type(f.artifact, enum_members, element, input.description)
			_, _ = retained_enum_add(f.artifact, index, 0, "A", exact_test_int("2"), false, {}, input.description, context.allocator)
			_, _ = retained_enum_add(f.artifact, index, 0, "B", exact_test_int("5"), false, {}, input.description, context.allocator)
			_ = retained_enum_finish(f.artifact, index)
			enum_array, _ := retained_enumerated_array(f.artifact, element, index, context.allocator, true)
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "x", members, .Variable, element, false, {})
			point, _ := retained_struct_type(f.artifact, members)
			soa_fixed, _ := retained_soa_type(f.artifact, point, 5, false, context.allocator)
			soa_slice, _ := retained_soa_type(f.artifact, point, 0, true, context.allocator)
			soa_dynamic, _ := retained_soa_type(f.artifact, point, 0, false, context.allocator, true, point)
			for example in ([?]struct {kind: Builtin_Kind, type: Type_ID, want: string}{
				{.Len, simd, "4"}, {.Cap, simd, "4"}, {.Len, enum_array, "4"},
				{.Cap, fixed_dynamic, "7"}, {.Len, soa_fixed, "5"}, {.Cap, soa_fixed, "5"},
			}) {
				report: Uncovered_Report
				result, error := retained_builtin_length(input, Builtin_ID(example.kind), &report, node, {mode = .Type, type = example.type})
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Constant)
					testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, example.want)
				}

				// Reference: m3builtin_length_enum.
				@(test)
				retained_builtin_length_handles_enum_types :: proc(t: ^testing.T) {
					f: Retained_Builtin_Test
					defer retained_builtin_test_destroy(&f)
					if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
					input := retained_builtin_test_input(&f)
					node, _ := syntax.node(f.tree, input.node)
					data := (^Retained_Checker_Data)(f.checker)
					for example in ([2]struct {kind: target.Basic_Kind, low, high, cap: string}{
						{.I8, "-3", "4", "8"}, {.U64, "0", "18446744073709551615", "18446744073709551616"},
					}) {
						base, _ := retained_typed_basic(f.artifact, example.kind)
						members, _ := artifact_scope(f.artifact, 0, .Block)
						enumeration, _ := retained_enum_type(f.artifact, members, base, input.description)
						_, _ = retained_enum_add(f.artifact, enumeration, 0, "A", exact_test_int(example.low), false, {}, input.description, context.allocator)
						_, _ = retained_enum_add(f.artifact, enumeration, 0, "_", exact_test_int(example.low), false, {}, input.description, context.allocator)
						_, _ = retained_enum_add(f.artifact, enumeration, 0, "B", exact_test_int(example.high), false, {}, input.description, context.allocator)
						_, _ = retained_enum_add(f.artifact, enumeration, 0, "C", exact_test_int(example.high), false, {}, input.description, context.allocator)
						_ = retained_enum_finish(f.artifact, enumeration)
						named, _ := artifact_distinct(f.artifact, enumeration)
						for kind in ([2]Builtin_Kind{.Len, .Cap}) {
							report: Uncovered_Report
							result, error := retained_builtin_length(input, Builtin_ID(kind), &report, node, {mode = .Type, type = named})
							if testing.expect_value(t, error, Error.None) {
								want := "3" if kind == .Len else example.cap
								testing.expect_value(t, result.mode, Addressing_Mode.Constant)
								testing.expect_value(t, data.values[int(result.exact) - 1].value.components[0].text, want)
							}
						}
					}
				}
			}
			for example in ([?]struct {kind: Builtin_Kind, type: Type_ID}{
				{.Len, fixed_dynamic}, {.Len, soa_slice}, {.Len, soa_dynamic}, {.Cap, soa_dynamic},
			}) {
				report: Uncovered_Report
				result, error := retained_builtin_length(input, Builtin_ID(example.kind), &report, node, {mode = .Variable, type = example.type})
				if testing.expect_value(t, error, Error.None) {
					testing.expect_value(t, result.mode, Addressing_Mode.Value)
				}
				entries: [1]Builtin_Uncovered
				report = {builtins = entries[:]}
				_, type_error := retained_builtin_length(input, Builtin_ID(example.kind), &report, node, {mode = .Type, type = example.type})
				testing.expect_value(t, type_error, Error.Uncovered_Construct)
			}
		}
	}
	uncovered: [2]Builtin_Uncovered
	report.builtins = uncovered[:]
	_, type_error := retained_builtin_length(input, Builtin_ID(Builtin_Kind.Len), &report, node, {mode = .Type, type = slice})
	testing.expect_value(t, type_error, Error.Uncovered_Construct)
	_, cap_error := retained_builtin_length(input, Builtin_ID(Builtin_Kind.Cap), &report, node, {mode = .Variable, type = slice})
	testing.expect_value(t, cap_error, Error.Uncovered_Construct)
}
