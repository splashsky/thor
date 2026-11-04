package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_bit_set_constant_out_of_bounds.
@(test)
retained_enum_bit_set_constant_bounds :: proc(t: ^testing.T) {
	for example in ([?]struct {value: string, explicit, valid: bool}{
		{"1", false, true}, {"0", false, false}, {"3", false, false},
		{"0", true, true}, {"3", true, false},
	}) {
		snapshot, _ := source.create_snapshot(1, "input", "{c,x}", context.allocator)
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Comma, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Close_Brace, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		defer syntax.destroy_tree(&tree)
		artifact, _ := create_artifact(context.allocator)
		defer destroy_artifact(&artifact)
		checker, _ := create_retained_checker(artifact, context.allocator)
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		members, _ := artifact_scope(artifact, scope, .Block)
		enum_type, _ := retained_enum_type(artifact, members, integer, description)
		named, _ := artifact_distinct(artifact, enum_type)
		_, _ = retained_enum_add(artifact, enum_type, named, "A", exact_test_int("1"), false, {}, description, context.allocator)
		_, _ = retained_enum_add(artifact, enum_type, named, "B", exact_test_int("2"), false, {}, description, context.allocator)
		if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		backing := Type_ID(0)
		if example.explicit {backing, _ = retained_typed_basic(artifact, .U64)}
		set, set_error := retained_enum_bit_set(artifact, named, backing, description, context.allocator)
		if !testing.expect_value(t, set_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		exact, _ := retained_store_exact(data, 0, exact_test_int(example.value))
		_, _ = retained_universe_add(data, "c", .Constant, {mode = .Constant, type = named, exact = exact})
		_, _ = retained_universe_add(data, "x", .Variable, {mode = .Variable, type = named})
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = set,
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.valid {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.type, set)
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
	}
}
