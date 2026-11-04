package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3builtin_type_of and m3builtin_type_of_untyped.
@(test)
retained_builtin_type_of_preserves_typed_identity :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {return}
	input := retained_builtin_test_input(&f)
	node, _ := syntax.node(f.tree, input.node)
	argument, _ := syntax.node(f.tree, 5)
	basic, _ := retained_typed_basic(f.artifact, .U32)
	distinct_type, _ := artifact_distinct(f.artifact, basic)
	report: Uncovered_Report
	result, error := retained_builtin_type_of(input, Builtin_ID(Builtin_Kind.Type_Of), &report, node, argument, {mode = .Constant, type = distinct_type})
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Type)
	testing.expect_value(t, result.type, distinct_type)
	testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
	uncovered: [1]Builtin_Uncovered
	report.builtins = uncovered[:]
	_, type_error := retained_builtin_type_of(input, Builtin_ID(Builtin_Kind.Type_Of), &report, node, argument, {mode = .Type, type = basic})
	testing.expect_value(t, type_error, Error.Uncovered_Construct)
}

// Reference: m3builtin_type_of_composite.
@(test)
retained_builtin_type_of_preserves_composite_identity :: proc(t: ^testing.T) {
	for domain in ([4]string{"struct", "array", "slice", "pointer"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		element, _ := retained_typed_basic(f.artifact, .U8)
		type: Type_ID
		switch domain {
		case "struct":
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "value", members, .Variable, element, false, {})
			type, _ = retained_struct_type(f.artifact, members)
		case "array":
			array, _ := artifact_array(f.artifact, element, 3)
			type, _ = artifact_distinct(f.artifact, array)
		case "slice": type, _ = artifact_slice(f.artifact, element)
		case "pointer": type, _ = artifact_pointer(f.artifact, element)
		}
		_, add_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = type})
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		report: Uncovered_Report
		result, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Type_Of), &report)
		if testing.expect_value(t, error, Error.None) {
			testing.expect_value(t, result.mode, Addressing_Mode.Type)
			testing.expect_value(t, result.type, type)
			testing.expect_value(t, result.provenance, syntax.Node_Ref{2, {1, 0, 4}})
		}
		retained_builtin_test_destroy(&f)
	}
}

// Reference: m3builtin_type_of_proven.
@(test)
retained_builtin_type_of_proven_enum_recursive_and_proc :: proc(t: ^testing.T) {
	for domain in ([3]string{"enum", "recursive", "proc"}) {
		f: Retained_Builtin_Test
		if !retained_builtin_test_make(t, &f, "L(x)", .Identifier) {retained_builtin_test_destroy(&f); return}
		syntax.destroy_tree(&f.tree)
		source.destroy_snapshot(&f.snapshot)
		snapshot, snapshot_error := source.create_snapshot(1, "input", "L(x) L((x))", context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {retained_builtin_test_destroy(&f); return}
		f.snapshot = snapshot
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
			{kind = .Identifier, span = {1, 2, 3}, origin = 2}, {kind = .Close_Paren, span = {1, 3, 4}, origin = 3},
			{kind = .Identifier, span = {1, 5, 6}, origin = 4}, {kind = .Open_Paren, span = {1, 6, 7}, origin = 5},
			{kind = .Open_Paren, span = {1, 7, 8}, origin = 6}, {kind = .Identifier, span = {1, 8, 9}, origin = 7},
			{kind = .Close_Paren, span = {1, 9, 10}, origin = 8}, {kind = .Close_Paren, span = {1, 10, 11}, origin = 9},
			{kind = .EOF, span = {1, 11, 11}, origin = 10},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 11}, tokens = {0, 11}},
			{kind = .Call_Expression, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Argument_List, parent = 2, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Call_Expression, parent = 1, span = {1, 5, 11}, tokens = {4, 10}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 5, 6}, tokens = {4, 5}},
			{kind = .Argument_List, parent = 6, span = {1, 6, 11}, tokens = {5, 10}},
			{kind = .Parenthesized_Expression, parent = 8, span = {1, 7, 10}, tokens = {6, 9}},
			{kind = .Identifier_Expression, parent = 9, span = {1, 8, 9}, tokens = {7, 8}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
		f.tree = tree
		universe, _ := artifact_scope(f.artifact, 0, .Universe)
		if !testing.expect_value(t, retained_initialize_universe(f.checker, universe, target.windows_amd64(), {}), Error.None) {
			retained_builtin_test_destroy(&f); return
		}
		f.scope = universe
		data := (^Retained_Checker_Data)(f.checker)
		value := Retained_Operand{mode = .Variable}
		switch domain {
		case "enum":
			symbol, _ := lookup_name(f.artifact, universe, "ODIN_OS")
			value, _ = retained_universe_operand(f.checker, symbol)
		case "recursive":
			named, _ := artifact_reserve_named(f.artifact)
			pointer, _ := artifact_pointer(f.artifact, named)
			members, _ := artifact_scope(f.artifact, 0, .Block)
			_, _ = artifact_symbol(f.artifact, "next", members, .Variable, pointer, false, {})
			structure, _ := retained_struct_type(f.artifact, members)
			testing.expect_value(t, artifact_complete_named(f.artifact, named, structure), Error.None)
			value.type = named
		case "proc":
			integer, _ := retained_typed_basic(f.artifact, .I32)
			value.type, _ = retained_test_proc(f.artifact, integer, integer, "", 1)
		}
		_, add_error := retained_universe_add(data, "x", .Variable, value)
		if !testing.expect_value(t, add_error, Error.None) {retained_builtin_test_destroy(&f); return}
		for node_id in ([2]syntax.Node_ID{2, 6}) {
			input := retained_builtin_test_input(&f)
			input.node = node_id
			entries: [1]Builtin_Uncovered
			report := Uncovered_Report{builtins = entries[:]}
			result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Type_Of), &report)
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Type)
				testing.expect_value(t, result.type, value.type)
			}
		}
		retained_builtin_test_destroy(&f)
	}
}

@(test)
retained_builtin_type_of_defers_polymorphic_composite :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	poly, _ := artifact_poly(f.artifact, "T")
	slice, _ := artifact_slice(f.artifact, poly)
	_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = slice})
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	_, error := check_retained_builtin(retained_builtin_test_input(&f), Builtin_ID(Builtin_Kind.Type_Of), &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}

@(test)
retained_builtin_type_of_untyped_finds_argument :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_test_make(t, &f, "L(1)", .Integer) {return}
	input := retained_builtin_test_input(&f)
	spelling := "L(1)"
	input.number_reader = {user_data = &spelling, decode = retained_conditional_test_number}
	messages: [1]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input.diagnostics = &sink
	report: Uncovered_Report
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Type_Of), &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "'type_of' of untyped integer cannot be determined")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 3})
	}
}
