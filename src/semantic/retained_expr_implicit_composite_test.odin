package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_implicit_composite and m3expr_implicit_bit_set_elements.
@(test)
retained_composite_hints_complete_enum_elements :: proc(t: ^testing.T) {
	for example in ([?]struct {kind: int, complete, constant: bool}{
		{0, true, false}, {1, true, false}, {2, true, false}, {3, true, false},
		{0, false, false}, {1, false, false}, {2, false, false}, {3, false, false},
		{0, true, true}, {1, true, true}, {2, true, true}, {3, true, true},
		{4, true, false}, {4, true, true},
	}) {
		keyed := example.kind == 1
		spelling := "{e=.A,n=x}" if keyed else "{.A,x}"
		snapshot, snapshot_error := source.create_snapshot(1, "input", spelling, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		positional_tokens := [?]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 3}}, {kind = .Comma, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .Close_Brace, span = {1, 5, 6}},
			{kind = .EOF, span = {1, 6, 6}},
		}
		positional_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Element_List, parent = 2, span = {1, 0, 6}, tokens = {0, 6}},
			{kind = .Implicit_Selector_Expression, parent = 3, span = {1, 1, 3}, tokens = {1, 3}},
			{kind = .Operator, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Name, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 4, 5}, tokens = {4, 5}},
		}
		keyed_tokens := [?]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Assign, span = {1, 2, 3}}, {kind = .Dot, span = {1, 3, 4}},
			{kind = .Identifier, span = {1, 4, 5}}, {kind = .Comma, span = {1, 5, 6}},
			{kind = .Identifier, span = {1, 6, 7}}, {kind = .Assign, span = {1, 7, 8}},
			{kind = .Identifier, span = {1, 8, 9}}, {kind = .Close_Brace, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		keyed_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Element_List, parent = 2, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Element_Value, parent = 3, span = {1, 1, 5}, tokens = {1, 5}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Implicit_Selector_Expression, parent = 4, span = {1, 3, 5}, tokens = {3, 5}},
			{kind = .Operator, parent = 7, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Name, parent = 7, span = {1, 4, 5}, tokens = {4, 5}},
			{kind = .Element_Value, parent = 3, span = {1, 6, 9}, tokens = {6, 9}},
			{kind = .Identifier_Expression, parent = 10, span = {1, 6, 7}, tokens = {6, 7}},
			{kind = .Operator, parent = 10, span = {1, 7, 8}, tokens = {7, 8}},
			{kind = .Identifier_Expression, parent = 10, span = {1, 8, 9}, tokens = {8, 9}},
		}
		tree, tree_error := syntax.create_tree(snapshot, keyed_tokens[:] if keyed else positional_tokens[:],
		                                      keyed_nodes[:] if keyed else positional_nodes[:], context.allocator)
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
		enum_members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		enum_type, _ := retained_enum_type(artifact, enum_members, integer, description)
		named, _ := artifact_distinct(artifact, enum_type)
		member, add_error := retained_enum_add(artifact, enum_type, named, "A", exact_test_int("0"), false, {}, description, context.allocator)
		if !testing.expect_value(t, add_error, Error.None) {return}
		if example.complete {
			if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		}
		hint: Type_ID
		second_type := named
		if example.kind <= 1 {
			members, _ := artifact_scope(artifact, scope, .Block)
			_, _ = artifact_symbol(artifact, "e", members, .Variable, named, false, {})
			_, _ = artifact_symbol(artifact, "n", members, .Variable, integer, false, {})
			hint, _ = retained_struct_type(artifact, members)
			second_type = integer
		} else if example.kind == 2 {
			hint, _ = artifact_array(artifact, named, 2)
		} else if example.kind == 3 {
			hint, _ = artifact_slice(artifact, named)
		} else {
			hint, _ = retained_enum_bit_set(artifact, named, 0, description, context.allocator)
		}
		data := (^Retained_Checker_Data)(checker)
		value := Retained_Operand{mode = .Variable, type = second_type}
		if example.constant {
			value.mode = .Constant
			if example.kind <= 1 {
				value.exact, _ = retained_store_exact(data, 0, exact_test_int("1"))
			} else if example.complete {
				value.exact, _ = retained_enum_member_exact(checker, named, member)
			}
		}
		_, binding_error := retained_universe_add(data, "x", .Constant if example.constant else .Variable, value)
		if !testing.expect_value(t, binding_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = hint,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if !example.complete || example.constant {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, hint)
			testing.expect_value(t, report.node_total, u64(0))
		}
	}
}
