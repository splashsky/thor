package semantic

import "../diagnostic"
import "../syntax"
import "../source"
import "../target"
import "core:testing"

@(private="package")
retained_builtin_expand_test_make :: proc(t: ^testing.T, f: ^Retained_Builtin_Test) -> bool {
	if !retained_builtin_test_make(t, f, "L(x)", .Identifier) {return false}
	universe, scope_error := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, scope_error, Error.None) {return false}
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return false}
	f.scope = universe
	return true
}

// Reference: m3builtin_expand_single.
@(test)
retained_builtin_expand_single_array_or_struct :: proc(t: ^testing.T) {
	for kind in ([?]Type_Kind{.Array, .Struct}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .I32)
		container: Type_ID
		if kind == .Array {
			container, _ = artifact_array(f.artifact, element, 1)
		} else {
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "field", members, .Variable, element, false, {})
			container, _ = retained_struct_type(f.artifact, members)
		}
		named, _ := artifact_distinct(f.artifact, container)
		_, add_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = named})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Expand_Values), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.type, element)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_expand_single and m3builtin_expand_alias.
@(test)
retained_builtin_expand_requires_represented_shape_and_callee :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .I32)
	array, _ := artifact_array(f.artifact, element, 0)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = array})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	input := retained_builtin_test_input(&f)
	_, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Expand_Values), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	node, _ := syntax.node(input.tree, 2)
	operand := Retained_Operand{mode = .Type, type = array}
	report = {builtins = entries[:]}
	_, error = retained_builtin_expand(input, Builtin_ID(Builtin_Kind.Expand_Values), &report, node, operand)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

// Reference: m3builtin_expand_tuple.
@(test)
retained_builtin_expand_constructs_tuples :: proc(t: ^testing.T) {
	for kind in ([?]Type_Kind{.Array, .Struct}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		integer, _ := retained_typed_basic(f.artifact, .Int)
		boolean, _ := retained_typed_basic(f.artifact, .Bool)
		second := integer
		container: Type_ID
		if kind == .Array {
			container, _ = artifact_array(f.artifact, integer, 2)
		} else {
			second = boolean
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "number", members, .Variable, integer, false, {})
			_, _ = artifact_symbol(f.artifact, "truth", members, .Variable, boolean, false, {})
			container, _ = retained_struct_type(f.artifact, members)
		}
		_, add_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = container})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		input := retained_builtin_test_input(&f)
		report: Uncovered_Report
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Expand_Values), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			count, count_error := tuple_count(f.artifact, result.type)
			testing.expect_value(t, count_error, Error.None)
			testing.expect_value(t, count, 2)
			for want, i in ([2]Type_ID{integer, second}) {
				got, got_error := tuple_element(f.artifact, result.type, i)
				testing.expect_value(t, got_error, Error.None)
				testing.expect_value(t, got, want)
				buffer: [16]u8
				length, name_error := tuple_element_name(f.artifact, result.type, i, buffer[:])
				testing.expect_value(t, name_error, Error.None)
				name := ""
				if kind == .Struct {name = "number" if i == 0 else "truth"}
				testing.expect_value(t, string(buffer[:length]), name)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_size_of_tuple.
@(test)
retained_builtin_layout_queries_defer_tuple_diagnostics :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .Int)
	tuple, _ := artifact_tuple(f.artifact, []Tuple_Element{{type = element}, {type = element}})
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Value, type = tuple})
	for kind in ([2]Builtin_Kind{.Size_Of, .Align_Of}) {
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(kind), &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
	}
}

// Reference: m3builtin_expand_alias.
@(test)
retained_builtin_expand_defers_legacy_alias :: proc(t: ^testing.T) {
	text := "expand_to_tuple"
	end := u64(len(text))
	snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [2]syntax.Token{
		{kind = .Identifier, span = {1, 0, end}},
		{kind = .EOF, span = {1, end, end}, origin = 1},
	}
	nodes := [2]syntax.Node{
		{kind = .File, span = {1, 0, end}, tokens = {0, 2}},
		{kind = .Identifier_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 1}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	input := Retained_Check_Input{tree = tree, snapshot = snapshot}
	testing.expect(t, !retained_builtin_expand_callee(input, 2))
}

// Reference: m3builtin_expand_alias.
@(test)
retained_builtin_expand_accepts_checked_callee :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	name := "expand_to_tuple"
	if !retained_builtin_test_make(t, &f, "expand_to_tuple(x)", .Identifier, u64(len(name))) {return}
	universe, _ := artifact_scope(f.artifact, 0, .Universe)
	if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {return}
	f.scope = universe
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .I32)
	array, _ := artifact_array(f.artifact, element, 1)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = array})
	input := retained_builtin_test_input(&f)
	messages: [1]diagnostic.Message
	text: [96]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	id := Builtin_ID(Builtin_Kind.Expand_Values)
	_, direct_error := check_retained_builtin(input, id, &report)
	testing.expect_value(t, direct_error, Error.Uncovered_Construct)
	report = {builtins = entries[:]}
	callee_input := input
	callee_input.node = 3
	callee, callee_error := check_retained_expression(callee_input, &report)
	if !testing.expect_value(t, callee_error, Error.None) {return}
	if !testing.expect_value(t, retained_check_builtin_callee(input, &report, callee, 4), Error.None) {return}
	testing.expect_value(t, sink.message_count, 1)
	testing.expect_value(t, messages[0].message, "'expand_to_tuple' has been replaced with 'expand_values'")
	result, result_error := retained_check_builtin_after_callee(input, id, &report)
	if testing.expect_value(t, result_error, Error.None) {
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.type, element)
		testing.expect_value(t, sink.message_count, 1)
	}
}
