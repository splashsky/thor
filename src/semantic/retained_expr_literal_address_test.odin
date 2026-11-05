package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3fmt_literal_address and its wrapped form.
@(test)
retained_address_of_composite_is_nonconstant :: proc(t: ^testing.T) {
	for constant in ([2]bool{false, true}) {
		snapshot, source_error := source.create_snapshot(1, "input", "&T{v}", context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .And, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Open_Brace, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Close_Brace, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Unary_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Composite_Expression, parent = 2, span = {1, 1, 5}, tokens = {1, 5}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Element_List, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
			{kind = .Identifier_Expression, parent = 6, span = {1, 3, 4}, tokens = {3, 4}},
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
		scope, _ := artifact_scope(artifact, universe, .Package)
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		members, _ := artifact_scope(artifact, scope, .Block)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, field_error := artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
		if !testing.expect_value(t, field_error, Error.None) {return}
		record, record_error := retained_struct_type(artifact, members)
		if !testing.expect_value(t, record_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		_, type_error := retained_universe_add(data, "T", .Type_Name, {mode = .Type, type = record})
		if !testing.expect_value(t, type_error, Error.None) {return}
		value := Retained_Operand{mode = .Variable, type = integer}
		kind := Symbol_Kind.Variable
		if constant {
			kind, value.mode = .Constant, .Constant
			value.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
		}
		_, value_error := retained_universe_add(data, "v", kind, value)
		if !testing.expect_value(t, value_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, result.mode, Addressing_Mode.Value)
		testing.expect_value(t, result.exact, Exact_ID(0))
		testing.expect_value(t, result.nonconstant_origin, syntax.Node_ID(2))
		pointer, pointer_error := type_info(artifact, result.type)
		testing.expect_value(t, pointer_error, Error.None)
		testing.expect_value(t, pointer.kind, Type_Kind.Pointer)
		testing.expect_value(t, pointer.elem_a, record)
		known, known_error := retained_operand_nonconstant(input, result, input.node)
		testing.expect_value(t, known_error, Error.None)
		testing.expect(t, known)
	}
}
