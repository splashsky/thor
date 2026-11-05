package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_optional_forward and m3runtime_optional_forward_wrapped.
@(test)
retained_optional_call_keeps_result_tuple :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "f()", .Identifier) {return}
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	f.scope, _ = artifact_scope(f.artifact, universe, .Package)
	testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None)
	params, _ := artifact_scope(f.artifact, f.scope, .Block)
	results, _ := artifact_scope(f.artifact, f.scope, .Block)
	integer, _ := retained_typed_basic(f.artifact, .Int)
	boolean, _ := retained_typed_basic(f.artifact, .Bool)
	testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", boolean, {}), Error.None)
	procedure, procedure_error := retained_proc_type(f.artifact, params, results, "contextless", optional = .Boolean)
	if !testing.expect_value(t, procedure_error, Error.None) {return}
	_, _ = retained_universe_add((^Retained_Checker_Data)(f.checker), "f", .Variable, {mode = .Value, type = procedure})
	report: Uncovered_Report
	operand, error := check_retained_expression(retained_builtin_test_input(&f), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, operand.mode, Addressing_Mode.Optional_Ok)
	testing.expect_value(t, operand.type, integer)
	testing.expect(t, operand.optional_results != 0)
	success, failure, split_error := retained_optional_split(f.checker, f.tree, operand)
	testing.expect_value(t, split_error, Error.None)
	testing.expect_value(t, success, integer)
	testing.expect_value(t, failure, boolean)
}

// Reference: m3expr_optional_split.
@(test)
retained_optional_split_checked_calls :: proc(t: ^testing.T) {
	for result_count in 1 ..= 4 {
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
		pointer, _ := artifact_pointer(f.artifact, integer)
		status := boolean
		if result_count == 4 {status = pointer}
		first_name := "first" if result_count == 3 else ""
		second_name := "second" if result_count == 3 else ""
		testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, first_name, integer, {}), Error.None)
		if result_count >= 2 {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, second_name, status, {}), Error.None)
		}
		if result_count == 3 {
			testing.expect_value(t, retained_proc_add(f.artifact, params, results, true, "", boolean, {}), Error.None)
		}
		procedure, _ := retained_proc_type(f.artifact, params, results, "contextless")
		data := (^Retained_Checker_Data)(f.checker)
		_, add_error := retained_universe_add(data, "f", .Variable, {mode = .Value, type = procedure})
		testing.expect_value(t, add_error, Error.None)
		report: Uncovered_Report
		child, check_error := check_retained_expression(retained_builtin_test_input(&f), &report)
		if !testing.expect_value(t, check_error, Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		success, failure, error := retained_optional_split(f.checker, f.tree, child)
		switch result_count {
		case 1:
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, success, Type_ID(0))
			testing.expect_value(t, failure, integer)
		case 2, 4:
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, success, integer)
			testing.expect_value(t, failure, status)
			child.mode = .Optional_Ok
			success, failure, error = retained_optional_split(f.checker, f.tree, child)
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, success, integer)
			testing.expect_value(t, failure, status)
		case 3:
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, failure, boolean)
			count, count_error := tuple_count(f.artifact, success)
			testing.expect_value(t, count_error, Error.None)
			testing.expect_value(t, count, 2)
			first, first_error := tuple_element(f.artifact, success, 0)
			second, second_error := tuple_element(f.artifact, success, 1)
			testing.expect_value(t, first_error, Error.None)
			testing.expect_value(t, second_error, Error.None)
			testing.expect_value(t, first, integer)
			testing.expect_value(t, second, boolean)
			name: [16]u8
			length, name_error := tuple_element_name(f.artifact, success, 0, name[:])
			testing.expect_value(t, name_error, Error.None)
			testing.expect_value(t, string(name[:length]), "first")
			length, name_error = tuple_element_name(f.artifact, success, 1, name[:])
			testing.expect_value(t, name_error, Error.None)
			testing.expect_value(t, string(name[:length]), "second")
		}
		child.mode, child.type = .Optional_Ok, integer
		_, _, error = retained_optional_split(f.checker, f.tree, child)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		child.provenance.span.end -= 1
		_, _, error = retained_optional_split(f.checker, f.tree, child)
		testing.expect_value(t, error, Error.Invalid_Value)
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3expr_optional_multi.
@(test)
retained_optional_split_multi_result_exit :: proc(t: ^testing.T) {
	text := "f() or_return"
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}},
		{kind = .Close_Paren, span = {1, 2, 3}}, {kind = .Kw_Or_Return, span = {1, 4, 13}},
		{kind = .EOF, span = {1, 13, 13}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 13}, tokens = {0, 5}},
		{kind = .Procedure_Expression, parent = 1, span = {1, 0, 13}, tokens = {0, 4}},
		{kind = .Or_Return_Expression, parent = 2, span = {1, 0, 13}, tokens = {0, 4}},
		{kind = .Call_Expression, parent = 3, span = {1, 0, 3}, tokens = {0, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Argument_List, parent = 4, span = {1, 1, 3}, tokens = {1, 3}},
		{kind = .Operator, parent = 3, span = {1, 4, 13}, tokens = {3, 4}},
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
	scope, _ := artifact_scope(artifact, universe, .Procedure)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	integer, _ := retained_typed_basic(artifact, .Int)
	boolean, _ := retained_typed_basic(artifact, .Bool)
	params, _ := artifact_scope(artifact, scope, .Block)
	results, _ := artifact_scope(artifact, scope, .Block)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", integer, {}), Error.None)
	testing.expect_value(t, retained_proc_add(artifact, params, results, true, "", boolean, {}), Error.None)
	function, function_error := retained_proc_type(artifact, params, results, "contextless")
	if !testing.expect_value(t, function_error, Error.None) {return}
	_, add_error := retained_universe_add((^Retained_Checker_Data)(checker), "f", .Variable, {mode = .Value, type = function})
	if !testing.expect_value(t, add_error, Error.None) {return}
	owner_params, _ := artifact_scope(artifact, scope, .Block)
	owner_results, _ := artifact_scope(artifact, scope, .Block)
	testing.expect_value(t, retained_proc_add(artifact, owner_params, owner_results, true, "", boolean, {}), Error.None)
	signature, signature_error := retained_proc_type(artifact, owner_params, owner_results, "")
	if !testing.expect_value(t, signature_error, Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 3, snapshot = snapshot,
		description = target.windows_amd64(), enclosing_procedure = signature, scratch = context.allocator,
	}
	report: Uncovered_Report
	result, result_error := check_retained_expression(input, &report)
	if !testing.expect_value(t, result_error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	count, count_error := tuple_count(artifact, result.type)
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count, 2)
	for index in 0..<count {
		element, element_error := tuple_element(artifact, result.type, index)
		testing.expect_value(t, element_error, Error.None)
		testing.expect_value(t, element, integer)
	}
}

// Verify the addressing-mode protocol independently of expression checking.
@(test)
retained_optional_split_optional_modes :: proc(t: ^testing.T) {
	for example in ([?]struct {assertion, published: bool}{
		{false, false}, {true, false}, {false, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "f()", .Identifier) {
			retained_builtin_test_destroy(&f)
			return
		}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		text := "m[k]"
		if example.assertion {text = "x.(int)"}
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.snapshot = snapshot
		tokens := [6]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}},
			{kind = .Open_Bracket, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2},
			{kind = .Close_Bracket, span = {1, 3, 4}, origin = 3},
			{kind = .EOF, span = {1, 4, 4}, origin = 4},
			{},
		}
		nodes := [5]syntax.Node{
			{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
			{kind = .Index_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Subscript, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		}
		token_count, node_count := 5, 5
		if example.assertion {
			tokens = [6]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}},
				{kind = .Dot, span = {1, 1, 2}, origin = 1},
				{kind = .Open_Paren, span = {1, 2, 3}, origin = 2},
				{kind = .Identifier, span = {1, 3, 6}, origin = 3},
				{kind = .Close_Paren, span = {1, 6, 7}, origin = 4},
				{kind = .EOF, span = {1, 7, 7}, origin = 5},
			}
			nodes = [5]syntax.Node{
				{kind = .File, span = {1, 0, 7}, tokens = {0, 6}},
				{kind = .Type_Assertion_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 5}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 3, 6}, tokens = {3, 4}},
				{},
			}
			token_count, node_count = 6, 4
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {
			retained_builtin_test_destroy(&f)
			return
		}
		f.tree = tree
		integer: Type_ID
		if example.published {
			integer, _ = artifact_integer(f.artifact, true, 64)
		} else {
			integer, _ = retained_typed_basic(f.artifact, .Int)
		}
		mode := Addressing_Mode.Map_Index
		if example.assertion {mode = .Optional_Ok}
		child := Retained_Operand{mode = mode, type = integer, provenance = {2, {1, 0, u64(len(text))}}}
		if example.published {
			testing.expect_value(t, publish_artifact(f.artifact), Error.None)
			_, _, error := retained_optional_split(f.checker, f.tree, child)
			testing.expect_value(t, error, Error.Published)
			retained_builtin_test_destroy(&f)
			continue
		}
		success, failure, error := retained_optional_split(f.checker, f.tree, child)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, success, integer)
		info, info_error := type_info(f.artifact, failure)
		testing.expect_value(t, info_error, Error.None)
		testing.expect_value(t, info.basic.typed, target.Basic_Kind.Bool)
		testing.expect_value(t, info.basic.untyped, Retained_Untyped_Kind.Invalid)
		_, repeat, repeat_error := retained_optional_split(f.checker, f.tree, child)
		testing.expect_value(t, repeat_error, Error.None)
		testing.expect_value(t, repeat, failure)
		child.mode = .Optional_Ok_Pointer
		_, _, error = retained_optional_split(f.checker, f.tree, child)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		child.mode = .Optional_Ok
		if !example.assertion {
			_, _, error = retained_optional_split(f.checker, f.tree, child)
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
