package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_implicit_context, m3expr_enum_comparison and m3expr_implicit_union_comparison.
@(test)
retained_enum_comparison_infers_implicit_selector :: proc(t: ^testing.T) {
	for example in ([?]struct {
		text: string,
		operator: type_of((syntax.Token{}).kind),
		implicit_left, expected, runtime, union_value, noncomparable, nested: bool,
	}{
		{"x == .A", .Equal, false, false, false, false, false, false},
		{".A == x", .Equal, true, false, false, false, false, false},
		{"x != .A", .Not_Equal, false, true, false, false, false, false},
		{".A <= x", .Less_Equal, true, true, false, false, false, false},
		{"x <= .A", .Less_Equal, false, false, false, false, false, false},
		{".A >= x", .Greater_Equal, true, false, false, false, false, false},
		{"x >= .A", .Greater_Equal, false, true, false, false, false, false},
		{".A == x", .Equal, true, false, true, false, false, false},
		{"x == .A", .Equal, false, false, true, true, false, false},
		{".A != x", .Not_Equal, true, false, true, true, false, false},
		{"x <= .A", .Less_Equal, false, false, true, true, false, false},
		{"x == .A", .Equal, false, false, true, true, true, false},
		{"x == .A", .Equal, false, false, true, true, false, true},
	}) {
		snapshot, snapshot_error := source.create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens: [5]syntax.Token
		nodes: [7]syntax.Node
		if example.implicit_left {
			tokens = {
				{kind = .Dot, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}, origin = 1},
				{kind = example.operator, span = {1, 3, 5}, origin = 2},
				{kind = .Identifier, span = {1, 6, 7}, origin = 3}, {kind = .EOF, span = {1, 7, 7}, origin = 4},
			}
			nodes = {
				{kind = .File, span = {1, 0, 7}, tokens = {0, 5}},
				{kind = .Binary_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 4}},
				{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
				{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Name, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Operator, parent = 2, span = {1, 3, 5}, tokens = {2, 3}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 6, 7}, tokens = {3, 4}},
			}
		} else {
			tokens = {
				{kind = .Identifier, span = {1, 0, 1}}, {kind = example.operator, span = {1, 2, 4}, origin = 1},
				{kind = .Dot, span = {1, 5, 6}, origin = 2}, {kind = .Identifier, span = {1, 6, 7}, origin = 3},
				{kind = .EOF, span = {1, 7, 7}, origin = 4},
			}
			nodes = {
				{kind = .File, span = {1, 0, 7}, tokens = {0, 5}},
				{kind = .Binary_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 4}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
				{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 5, 7}, tokens = {2, 4}},
				{kind = .Operator, parent = 5, span = {1, 5, 6}, tokens = {2, 3}},
				{kind = .Name, parent = 5, span = {1, 6, 7}, tokens = {3, 4}},
			}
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
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		base, _ := retained_typed_basic(artifact, .I8)
		enum_type, _ := retained_enum_type(artifact, members, base, description)
		named, _ := artifact_distinct(artifact, enum_type)
		member_a, add_error := retained_enum_add(artifact, enum_type, named, "A", exact_test_int("-1"), false, {}, description, context.allocator)
		if !testing.expect_value(t, add_error, Error.None) {return}
		symbol, add_b_error := retained_enum_add(artifact, enum_type, named, "B", exact_test_int("1"), false, {}, description, context.allocator)
		if !testing.expect_value(t, add_b_error, Error.None) {return}
		if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		exact, exact_error := retained_enum_member_exact(checker, named, symbol)
		if !testing.expect_value(t, exact_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		operand := Retained_Operand{mode = .Constant, type = named, exact = exact}
		kind := Symbol_Kind.Constant
		if example.runtime {
			kind = .Variable
			operand.mode, operand.exact = .Variable, 0
		}
		if example.union_value {
			union_members, _ := artifact_scope(artifact, scope, .Block)
			if !testing.expect_value(t, retained_union_add(artifact, union_members, named, {}), Error.None) {return}
			variant := base
			if example.noncomparable {variant, _ = artifact_slice(artifact, base)}
			if !testing.expect_value(t, retained_union_add(artifact, union_members, variant, {}), Error.None) {return}
			union_type, union_error := retained_union_type(artifact, union_members)
			if !testing.expect_value(t, union_error, Error.None) {return}
			if example.nested {
				outer_members, _ := artifact_scope(artifact, scope, .Block)
				if !testing.expect_value(t, retained_union_add(artifact, outer_members, union_type, {}), Error.None) {return}
				if !testing.expect_value(t, retained_union_add(artifact, outer_members, base, {}), Error.None) {return}
				union_type, union_error = retained_union_type(artifact, outer_members)
				if !testing.expect_value(t, union_error, Error.None) {return}
			}
			operand.type = union_type
		}
		_, binding_error := retained_universe_add(data, "x", kind, operand)
		if !testing.expect_value(t, binding_error, Error.None) {return}
		messages: [2]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
		}
		owner, owner_error := artifact_symbol(artifact, "owner", scope, .Procedure, 0, false, {})
		if !testing.expect_value(t, owner_error, Error.None) {return}
		input.retention_owner = owner
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.union_value && (example.noncomparable || example.nested || example.operator == .Less_Equal) {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		dependency_count, dependency_error := retention_dependency_count(artifact)
		testing.expect_value(t, dependency_error, Error.None)
		if !testing.expect_value(t, dependency_count, 1) {return}
		dependency, dependency_at_error := retention_dependency_at(artifact, 0)
		testing.expect_value(t, dependency_at_error, Error.None)
		testing.expect_value(t, dependency.owner, owner)
		testing.expect_value(t, dependency.symbol, member_a)
		testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Reference)
		testing.expect_value(t, result.mode, Addressing_Mode.Value if example.runtime else .Constant)
		testing.expect_value(t, result.provenance, syntax.Node_Ref{2, nodes[1].span})
		if example.runtime {
			testing.expect_value(t, result.exact, Exact_ID(0))
		} else if testing.expect(t, result.exact != 0) {
			value := data.values[int(result.exact) - 1].value
			testing.expect_value(t, value.kind, Exact_Kind.Bool)
			testing.expect_value(t, value.boolean, example.expected)
		}
		testing.expect_value(t, report.node_total, u64(0))
		testing.expect_value(t, sink.message_count, 0)
	}
}

// Reference: m3expr_implicit_context.
@(test)
retained_conditional_infers_implicit_enum_branch :: proc(t: ^testing.T) {
	for left in ([?]bool{true, false}) {
		spelling := ".A if true else x" if left else "x if true else .A"
		snapshot, snapshot_error := source.create_snapshot(1, "input", spelling, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens: [7]syntax.Token
		nodes: [9]syntax.Node
		if left {
			tokens = {
				{kind = .Dot, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}, origin = 1},
				{kind = .Kw_If, span = {1, 3, 5}, origin = 2}, {kind = .Identifier, span = {1, 6, 10}, origin = 3},
				{kind = .Kw_Else, span = {1, 11, 15}, origin = 4}, {kind = .Identifier, span = {1, 16, 17}, origin = 5},
				{kind = .EOF, span = {1, 17, 17}, origin = 6},
			}
			nodes = {
				{kind = .File, span = {1, 0, 17}, tokens = {0, 7}},
				{kind = .Conditional_Expression, parent = 1, span = {1, 0, 17}, tokens = {0, 6}},
				{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
				{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Name, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Operator, parent = 2, span = {1, 3, 5}, tokens = {2, 3}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 6, 10}, tokens = {3, 4}},
				{kind = .Operator, parent = 2, span = {1, 11, 15}, tokens = {4, 5}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 16, 17}, tokens = {5, 6}},
			}
		} else {
			tokens = {
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Kw_If, span = {1, 2, 4}, origin = 1},
				{kind = .Identifier, span = {1, 5, 9}, origin = 2}, {kind = .Kw_Else, span = {1, 10, 14}, origin = 3},
				{kind = .Dot, span = {1, 15, 16}, origin = 4}, {kind = .Identifier, span = {1, 16, 17}, origin = 5},
				{kind = .EOF, span = {1, 17, 17}, origin = 6},
			}
			nodes = {
				{kind = .File, span = {1, 0, 17}, tokens = {0, 7}},
				{kind = .Conditional_Expression, parent = 1, span = {1, 0, 17}, tokens = {0, 6}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Operator, parent = 2, span = {1, 2, 4}, tokens = {1, 2}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 5, 9}, tokens = {2, 3}},
				{kind = .Operator, parent = 2, span = {1, 10, 14}, tokens = {3, 4}},
				{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 15, 17}, tokens = {4, 6}},
				{kind = .Operator, parent = 7, span = {1, 15, 16}, tokens = {4, 5}},
				{kind = .Name, parent = 7, span = {1, 16, 17}, tokens = {5, 6}},
			}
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
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		base, _ := retained_typed_basic(artifact, .I8)
		enum_type, _ := retained_enum_type(artifact, members, base, description)
		named, _ := artifact_distinct(artifact, enum_type)
		_, add_error := retained_enum_add(artifact, enum_type, named, "A", exact_test_int("-1"), false, {}, description, context.allocator)
		if !testing.expect_value(t, add_error, Error.None) {return}
		if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		_, binding_error := retained_universe_add(data, "x", .Variable, {mode = .Variable, type = named})
		if !testing.expect_value(t, binding_error, Error.None) {return}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator,
		}
		for hint in ([?]Type_ID{0, named}) {
			input.expected_type = hint
			report: Uncovered_Report
			operand, error := check_retained_expression(input, &report)
			if !testing.expect_value(t, error, Error.None) {return}
			testing.expect_value(t, operand.mode, Addressing_Mode.Value)
			testing.expect_value(t, operand.type, named)
			testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, nodes[1].span})
			testing.expect_value(t, report.node_total, u64(0))
		}
	}
}

// Reference: m3expr_enum_comparison.
@(test)
retained_conditional_two_implicit_enum_branches_require_hint :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", ".A if true else .B", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Dot, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}, origin = 1},
		{kind = .Kw_If, span = {1, 3, 5}, origin = 2}, {kind = .Identifier, span = {1, 6, 10}, origin = 3},
		{kind = .Kw_Else, span = {1, 11, 15}, origin = 4}, {kind = .Dot, span = {1, 16, 17}, origin = 5},
		{kind = .Identifier, span = {1, 17, 18}, origin = 6}, {kind = .EOF, span = {1, 18, 18}, origin = 7},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 18}, tokens = {0, 8}},
		{kind = .Conditional_Expression, parent = 1, span = {1, 0, 18}, tokens = {0, 7}},
		{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Operator, parent = 3, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Operator, parent = 2, span = {1, 3, 5}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 6, 10}, tokens = {3, 4}},
		{kind = .Operator, parent = 2, span = {1, 11, 15}, tokens = {4, 5}},
		{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 16, 18}, tokens = {5, 7}},
		{kind = .Operator, parent = 9, span = {1, 16, 17}, tokens = {5, 6}},
		{kind = .Name, parent = 9, span = {1, 17, 18}, tokens = {6, 7}},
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
	members, _ := artifact_scope(artifact, scope, .Block)
	description := target.windows_amd64()
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	base, _ := retained_typed_basic(artifact, .Int)
	enum_type, _ := retained_enum_type(artifact, members, base, description)
	named, _ := artifact_distinct(artifact, enum_type)
	for example in ([?]struct {name, value: string}{{"A", "0"}, {"B", "1"}}) {
		_, add_error := retained_enum_add(artifact, enum_type, named, example.name, exact_test_int(example.value), false, {}, description, context.allocator)
		if !testing.expect_value(t, add_error, Error.None) {return}
	}
	if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
	messages: [2]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
	}
	report: Uncovered_Report
	_, unhinted_error := check_retained_expression(input, &report)
	testing.expect_value(t, unhinted_error, Error.Uncovered_Construct)
	testing.expect_value(t, sink.message_count, 0)
	input.expected_type = named
	report = {}
	result, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	testing.expect_value(t, result.type, named)
	testing.expect_value(t, report.node_total, u64(0))
	testing.expect_value(t, sink.message_count, 0)
}
