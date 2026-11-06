package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"
import "core:testing"

// Reference: m3runtime_compound_bit_set_selector and m3runtime_compound_bit_set_element.
@(test)
retained_bit_set_composite_reports_invalid_elements :: proc(t: ^testing.T) {
	for selector in ([2]bool{true, false}) {
		text := "{.Missing}" if selector else "{x}"
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		selector_tokens := [?]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}},
			{kind = .Identifier, span = {1, 2, 9}}, {kind = .Close_Brace, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		selector_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 5}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 4}},
			{kind = .Element_List, parent = 2, span = {1, 0, 10}, tokens = {0, 4}},
			{kind = .Implicit_Selector_Expression, parent = 3, span = {1, 1, 9}, tokens = {1, 3}},
			{kind = .Operator, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Name, parent = 4, span = {1, 2, 9}, tokens = {2, 3}},
		}
		value_tokens := [?]syntax.Token{
			{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 2}},
			{kind = .Close_Brace, span = {1, 2, 3}}, {kind = .EOF, span = {1, 3, 3}},
		}
		value_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 3}, tokens = {0, 4}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Element_List, parent = 2, span = {1, 0, 3}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		}
		tree, tree_error := syntax.create_tree(snapshot, selector_tokens[:] if selector else value_tokens[:],
		                                      selector_nodes[:] if selector else value_nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		pkg, _ := artifact_scope(artifact, universe, .Package)
		members, _ := artifact_scope(artifact, pkg, .Block)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
		integer, _ := retained_typed_basic(artifact, .Int)
		enum_type, _ := retained_enum_type(artifact, members, integer, description)
		named, _ := artifact_distinct(artifact, enum_type)
		_, add_error := retained_enum_add(artifact, enum_type, named, "A", exact_test_int("0"), false, {}, description, context.allocator)
		if !testing.expect_value(t, add_error, Error.None) {return}
		if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
		_, _ = artifact_symbol(artifact, "E", pkg, .Type_Name, named, false, {})
		set, set_error := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
		if !testing.expect_value(t, set_error, Error.None) {return}
		_, binding_error := retained_universe_add((^Retained_Checker_Data)(checker), "x", .Variable, {mode = .Variable, type = integer})
		if !testing.expect_value(t, binding_error, Error.None) {return}
		messages: [2]diagnostic.Message
		message_text: [512]u8
		notes: [8]string
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:], notes = notes[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = pkg, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, expected_type = set, diagnostics = &sink,
		}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if !testing.expect_value(t, sink.message_count, 1) {return}
		expected := "Undeclared name 'Missing' for type 'enum int {A}'" if selector else
		            "Cannot assign value 'x' of type 'int' to 'E' in a bit_set literal"
		testing.expect_value(t, messages[0].message, expected)
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 9} if selector else source.Span{1, 1, 2})
	}
}

// Reference: m3runtime_constant_compound_sequence and m3runtime_constant_compound_simd_short.
@(test)
retained_constant_sequence_owns_elements_across_trials :: proc(t: ^testing.T) {
	text := "{3,5}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Integer, span = {1, 1, 2}},
		{kind = .Comma, span = {1, 2, 3}}, {kind = .Integer, span = {1, 3, 4}},
		{kind = .Close_Brace, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Literal_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Literal_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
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
	integer, _ := retained_typed_basic(artifact, .I32)
	vector, _ := retained_simd_type(artifact, integer, 4)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator, expected_type = vector,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	checkpoint := retained_generic_checkpoint(checker)
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	data := (^Retained_Checker_Data)(checker)
	stored := data.values[int(value.exact) - 1]
	if !testing.expect_value(t, len(stored.compound_elements), 2) {return}
	testing.expect_value(t, data.values[int(stored.compound_elements[0]) - 1].value.components[0].text, "3")
	testing.expect_value(t, data.values[int(stored.compound_elements[1]) - 1].value.components[0].text, "5")
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	trial, trial_error := retained_generic_trial_checker(checker, fork, context.allocator)
	if !testing.expect_value(t, trial_error, Error.None) {return}
	defer destroy_retained_checker(&trial)
	retained_generic_rollback(checker, checkpoint)
	fork_data := (^Retained_Checker_Data)(trial)
	fork_value := fork_data.values[int(value.exact) - 1]
	if !testing.expect_value(t, len(fork_value.compound_elements), 2) {return}
	testing.expect_value(t, fork_data.values[int(fork_value.compound_elements[1]) - 1].value.components[0].text, "5")
}

// Reference: m3runtime_constant_bit_set and its wrapped form.
@(test)
retained_constant_range_bit_set_uses_lower_bound :: proc(t: ^testing.T) {
	text := "{3,5}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Brace, span = {1, 0, 1}}, {kind = .Integer, span = {1, 1, 2}},
		{kind = .Comma, span = {1, 2, 3}}, {kind = .Integer, span = {1, 3, 4}},
		{kind = .Close_Brace, span = {1, 4, 5}}, {kind = .EOF, span = {1, 5, 5}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 5}, tokens = {0, 6}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Element_List, parent = 2, span = {1, 0, 5}, tokens = {0, 5}},
		{kind = .Literal_Expression, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
		{kind = .Literal_Expression, parent = 3, span = {1, 3, 4}, tokens = {3, 4}},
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
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	backing, _ := retained_typed_basic(artifact, .U8)
	set, set_error := retained_range_bit_set(artifact, integer, backing, 3, 5, description)
	if !testing.expect_value(t, set_error, Error.None) {return}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, expected_type = set,
		number_reader = {user_data = &text, decode = retained_conditional_test_number},
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	exact := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value
	testing.expect_value(t, exact.components[0].text, "5")
}

// Reference: m3runtime_constant_bit_set and its wrapped form.
@(test)
retained_constant_bit_set_records_type_and_member_dependencies :: proc(t: ^testing.T) {
	text := "S{.A,.B,.B}"
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Brace, span = {1, 1, 2}},
		{kind = .Dot, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
		{kind = .Comma, span = {1, 4, 5}}, {kind = .Dot, span = {1, 5, 6}},
		{kind = .Identifier, span = {1, 6, 7}}, {kind = .Comma, span = {1, 7, 8}},
		{kind = .Dot, span = {1, 8, 9}}, {kind = .Identifier, span = {1, 9, 10}},
		{kind = .Close_Brace, span = {1, 10, 11}}, {kind = .EOF, span = {1, 11, 11}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 11}, tokens = {0, 12}},
		{kind = .Composite_Expression, parent = 1, span = {1, 0, 11}, tokens = {0, 11}},
		{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Element_List, parent = 2, span = {1, 1, 11}, tokens = {1, 11}},
		{kind = .Implicit_Selector_Expression, parent = 4, span = {1, 2, 4}, tokens = {2, 4}},
		{kind = .Operator, parent = 5, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Name, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
		{kind = .Implicit_Selector_Expression, parent = 4, span = {1, 5, 7}, tokens = {5, 7}},
		{kind = .Operator, parent = 8, span = {1, 5, 6}, tokens = {5, 6}},
		{kind = .Name, parent = 8, span = {1, 6, 7}, tokens = {6, 7}},
		{kind = .Implicit_Selector_Expression, parent = 4, span = {1, 8, 10}, tokens = {8, 10}},
		{kind = .Operator, parent = 11, span = {1, 8, 9}, tokens = {8, 9}},
		{kind = .Name, parent = 11, span = {1, 9, 10}, tokens = {9, 10}},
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
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	members, _ := artifact_scope(artifact, pkg, .Block)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	base, enum_error := retained_enum_type(artifact, members, integer, description)
	if !testing.expect_value(t, enum_error, Error.None) {return}
	named, _ := artifact_distinct(artifact, base)
	first, first_error := retained_enum_add(artifact, base, named, "A", exact_test_int("-2"), false, {}, description, context.allocator)
	second, second_error := retained_enum_add(artifact, base, named, "B", exact_test_int("1"), false, {}, description, context.allocator)
	if !testing.expect_value(t, first_error, Error.None) || !testing.expect_value(t, second_error, Error.None) {return}
	testing.expect_value(t, retained_enum_finish(artifact, base), Error.None)
	set, set_error := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
	if !testing.expect_value(t, set_error, Error.None) {return}
	set_symbol, _ := artifact_symbol(artifact, "S", pkg, .Type_Name, set, false, {})
	owner, _ := artifact_symbol(artifact, "Mask", pkg, .Constant, 0, false, {})
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, retention_owner = owner,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	testing.expect_value(t, value.type, set)
	exact := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value
	testing.expect_value(t, exact.components[0].text, "9")
	count, count_error := retention_dependency_count(artifact)
	testing.expect_value(t, count_error, Error.None)
	if testing.expect_value(t, count, 4) {
		expected := [?]Symbol_ID{set_symbol, first, second, second}
		for symbol, index in expected {
			dependency, dependency_error := retention_dependency_at(artifact, index)
			testing.expect_value(t, dependency_error, Error.None)
			testing.expect_value(t, dependency.owner, owner)
			testing.expect_value(t, dependency.symbol, symbol)
			testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Reference)
		}
	}
}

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
		spelling := "{n=x,e=.A}" if keyed else "{.A,x}"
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
			{kind = .Assign, span = {1, 2, 3}}, {kind = .Identifier, span = {1, 3, 4}},
			{kind = .Comma, span = {1, 4, 5}}, {kind = .Identifier, span = {1, 5, 6}},
			{kind = .Assign, span = {1, 6, 7}}, {kind = .Dot, span = {1, 7, 8}},
			{kind = .Identifier, span = {1, 8, 9}}, {kind = .Close_Brace, span = {1, 9, 10}},
			{kind = .EOF, span = {1, 10, 10}},
		}
		keyed_nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 10}, tokens = {0, 11}},
			{kind = .Composite_Expression, parent = 1, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Element_List, parent = 2, span = {1, 0, 10}, tokens = {0, 10}},
			{kind = .Element_Value, parent = 3, span = {1, 1, 4}, tokens = {1, 4}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 1, 2}, tokens = {1, 2}},
			{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
			{kind = .Identifier_Expression, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
			{kind = .Element_Value, parent = 3, span = {1, 5, 9}, tokens = {5, 9}},
			{kind = .Identifier_Expression, parent = 8, span = {1, 5, 6}, tokens = {5, 6}},
			{kind = .Operator, parent = 8, span = {1, 6, 7}, tokens = {6, 7}},
			{kind = .Implicit_Selector_Expression, parent = 8, span = {1, 7, 9}, tokens = {7, 9}},
			{kind = .Operator, parent = 11, span = {1, 7, 8}, tokens = {7, 8}},
			{kind = .Name, parent = 11, span = {1, 8, 9}, tokens = {8, 9}},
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
		if !example.complete {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, result.mode, Addressing_Mode.Constant if example.constant else Addressing_Mode.Value)
			testing.expect_value(t, result.type, hint)
			testing.expect_value(t, report.node_total, u64(0))
			if example.constant && result.exact != 0 && example.kind == 4 {
				exact := (^Retained_Checker_Data)(checker).values[int(result.exact) - 1].value
				testing.expect_value(t, exact.components[0].text, "1")
			}
			if example.constant && result.exact != 0 && (example.kind == 2 || example.kind == 3) {
				exact := (^Retained_Checker_Data)(checker).values[int(result.exact) - 1]
				testing.expect_value(t, exact.value.kind, Exact_Kind.Compound)
				testing.expect_value(t, len(exact.compound_elements), 2)
			}
			if example.constant && result.exact != 0 && example.kind <= 1 {
				values := (^Retained_Checker_Data)(checker).values
				exact := values[int(result.exact) - 1]
				if testing.expect_value(t, len(exact.compound_elements), 2) {
					testing.expect_value(t, values[int(exact.compound_elements[0]) - 1].value.components[0].text, "0")
					testing.expect_value(t, values[int(exact.compound_elements[1]) - 1].value.components[0].text, "1")
				}
			}
		}
	}
}
