package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_implicit_enum_unknown, m3expr_implicit_enum_unknown_wrapped,
// m3expr_implicit_bit_set_diagnostic and m3expr_implicit_bit_set_diagnostic_wrapped.
@(test)
retained_implicit_enum_reports_missing_member :: proc(t: ^testing.T) {
	for wrapped in ([2]bool{false, true}) {
		text := "(.Appl)" if wrapped else ".Appl"
		snapshot, _ := source.create_snapshot(1, "input", text, context.allocator)
		tokens: [5]syntax.Token
		nodes: [5]syntax.Node
		token_count, node_count := 3, 4
		if wrapped {
			tokens = {
				{kind = .Open_Paren, span = {1, 0, 1}}, {kind = .Dot, span = {1, 1, 2}, origin = 1},
				{kind = .Identifier, span = {1, 2, 6}, origin = 2}, {kind = .Close_Paren, span = {1, 6, 7}, origin = 3},
				{kind = .EOF, span = {1, 7, 7}, origin = 4},
			}
			nodes = {
				{kind = .File, span = {1, 0, 7}, tokens = {0, 5}},
				{kind = .Parenthesized_Expression, parent = 1, span = {1, 0, 7}, tokens = {0, 4}},
				{kind = .Implicit_Selector_Expression, parent = 2, span = {1, 1, 6}, tokens = {1, 3}},
				{kind = .Operator, parent = 3, span = {1, 1, 2}, tokens = {1, 2}},
				{kind = .Name, parent = 3, span = {1, 2, 6}, tokens = {2, 3}},
			}
			token_count, node_count = 5, 5
		} else {
			tokens = {
				{kind = .Dot, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 5}, origin = 1},
				{kind = .EOF, span = {1, 5, 5}, origin = 2}, {}, {},
			}
			nodes = {
				{kind = .File, span = {1, 0, 5}, tokens = {0, 3}},
				{kind = .Implicit_Selector_Expression, parent = 1, span = {1, 0, 5}, tokens = {0, 2}},
				{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Name, parent = 2, span = {1, 1, 5}, tokens = {1, 2}}, {},
			}
		}
		tree, _ := syntax.create_tree(snapshot, tokens[:token_count], nodes[:node_count], context.allocator)
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		scope, _ := artifact_scope(artifact, 0, .Package)
		members, _ := artifact_scope(artifact, scope, .Block)
		description := target.windows_amd64()
		base, _ := retained_typed_basic(artifact, .Int)
		enum_type, _ := retained_enum_type(artifact, members, base, description)
		named, _ := artifact_distinct(artifact, enum_type)
		_, _ = artifact_symbol(artifact, "E", scope, .Type_Name, named, false, {})
		_, _ = retained_enum_add(artifact, enum_type, named, "Apple", exact_test_int("0"), false, {}, description, context.allocator)
		_ = retained_enum_finish(artifact, enum_type)
		messages: [1]diagnostic.Message
		notes: [2]string
		buffer: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = buffer[:]}
		input := Retained_Check_Input{checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink, expected_type = named}
		report: Uncovered_Report
		value, error := check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Undeclared name 'Appl' for type 'E'")
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 6} if wrapped else source.Span{1, 1, 5})
			if testing.expect_value(t, len(messages[0].notes), 2) {
				testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean?")
				testing.expect_value(t, messages[0].notes[1], "\t\tApple")
			}
		}
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		set, set_error := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
		if !testing.expect_value(t, set_error, Error.None) {return}
		sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
		input.diagnostics, input.expected_type = &sink, set
		value, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Cannot convert enum value to 'bit_set[E]'")
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 6} if wrapped else source.Span{1, 1, 5})
			if testing.expect_value(t, len(messages[0].notes), 1) {
				testing.expect_value(t, messages[0].notes[0], "\tSuggestion: Did you mean '{ .Appl }'?")
			}
		}
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		other_members, _ := artifact_scope(artifact, scope, .Block)
		other_enum, _ := retained_enum_type(artifact, other_members, base, description)
		other_named, _ := artifact_distinct(artifact, other_enum)
		_, _ = artifact_symbol(artifact, "F", scope, .Type_Name, other_named, false, {})
		_, _ = retained_enum_add(artifact, other_enum, other_named, "Banana", exact_test_int("0"), false, {}, description, context.allocator)
		_ = retained_enum_finish(artifact, other_enum)
		sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
		input.diagnostics, input.expected_type = &sink, other_named
		value, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, "Undeclared name 'Appl' for type 'F'")
			testing.expect_value(t, len(messages[0].notes), 0)
		}
		ambiguous_members, _ := artifact_scope(artifact, scope, .Block)
		ambiguous_enum, _ := retained_enum_type(artifact, ambiguous_members, base, description)
		ambiguous_named, _ := artifact_distinct(artifact, ambiguous_enum)
		_, _ = artifact_symbol(artifact, "G", scope, .Type_Name, ambiguous_named, false, {})
		_, _ = retained_enum_add(artifact, ambiguous_enum, ambiguous_named, "Apple", exact_test_int("0"), false, {}, description, context.allocator)
		_, _ = retained_enum_add(artifact, ambiguous_enum, ambiguous_named, "Apply", exact_test_int("1"), false, {}, description, context.allocator)
		_ = retained_enum_finish(artifact, ambiguous_enum)
		sink.message_count, sink.note_count, sink.text_count = 0, 0, 0
		input.expected_type = ambiguous_named
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
		syntax.destroy_tree(&tree)
		source.destroy_snapshot(&snapshot)
	}
}

// Reference: or_else_pair_implicit_enum_clean, or_else_pair_implicit_int_reject,
// or_else_pair_implicit_bool_group_reject, or_else_pair_implicit_spacing_reject
// m3expr_implicit_basic_types, m3expr_implicit_union, m3expr_nested_union_selector,
// m3expr_implicit_nominal_types, m3expr_implicit_collection_types,
// m3expr_implicit_union_no_match and m3expr_implicit_union_ambiguous.
@(test)
retained_implicit_enum_selector_uses_hint :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "input", ". Missing", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [3]syntax.Token{
		{kind = .Dot, span = {1, 0, 1}},
		{kind = .Identifier, span = {1, 2, 9}, origin = 1},
		{kind = .EOF, span = {1, 9, 9}, origin = 2},
	}
	nodes := [4]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 3}},
		{kind = .Implicit_Selector_Expression, parent = 1, span = {1, 0, 9}, tokens = {0, 2}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 2, 9}, tokens = {1, 2}},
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
	base, _ := retained_typed_basic(artifact, .Int)
	enum_type, enum_error := retained_enum_type(artifact, members, base, description)
	if !testing.expect_value(t, enum_error, Error.None) {return}
	buffer: [32]u8
	exact_value, value_error := exact_rune(42, buffer[:])
	if !testing.expect_value(t, value_error, Error.None) {return}
	symbol, member_error := retained_enum_add(artifact, enum_type, 0, "Missing", exact_value, false, {}, description, context.allocator)
	if !testing.expect_value(t, member_error, Error.None) {return}
	if !testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None) {return}
	messages: [1]diagnostic.Message
	text: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator, diagnostics = &sink,
		expected_type = enum_type,
	}
	report: Uncovered_Report
	value, error := check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	testing.expect_value(t, value.type, enum_type)
	testing.expect_value(t, value.symbol, symbol)
	formatted, format_error := retained_exact_format(checker, value.exact, 36, buffer[:], context.allocator)
	testing.expect_value(t, format_error, Error.None)
	testing.expect_value(t, formatted, "42")
	other_members, _ := artifact_scope(artifact, scope, .Block)
	other, other_error := retained_enum_type(artifact, other_members, base, description)
	if !testing.expect_value(t, other_error, Error.None) {return}
	_, other_error = retained_enum_add(artifact, other, 0, "Other", exact_value, false, {}, description, context.allocator)
	if !testing.expect_value(t, other_error, Error.None) ||
	   !testing.expect_value(t, retained_enum_finish(artifact, other), Error.None) {return}
	ambiguous_members, _ := artifact_scope(artifact, scope, .Block)
	ambiguous, ambiguous_error := retained_enum_type(artifact, ambiguous_members, base, description)
	if !testing.expect_value(t, ambiguous_error, Error.None) {return}
	different, _ := exact_rune(43, buffer[:])
	_, ambiguous_error = retained_enum_add(artifact, ambiguous, 0, "Missing", different, false, {}, description, context.allocator)
	if !testing.expect_value(t, ambiguous_error, Error.None) ||
	   !testing.expect_value(t, retained_enum_finish(artifact, ambiguous), Error.None) {return}
	incomplete_members, _ := artifact_scope(artifact, scope, .Block)
	incomplete, incomplete_error := retained_enum_type(artifact, incomplete_members, base, description)
	if !testing.expect_value(t, incomplete_error, Error.None) {return}
	reserved, reserved_error := artifact_reserve_named(artifact)
	if !testing.expect_value(t, reserved_error, Error.None) {return}
	owner, owner_error := artifact_symbol(artifact, "owner", scope, .Procedure, 0, false, {})
	if !testing.expect_value(t, owner_error, Error.None) {return}
	nested: Type_ID
	for variants, index in ([5][2]Type_ID{{enum_type, other}, {enum_type, ambiguous}, {enum_type, incomplete}, {other, base}, {enum_type, reserved}}) {
		union_members, _ := artifact_scope(artifact, scope, .Block)
		for variant in variants {
			if !testing.expect_value(t, retained_union_add(artifact, union_members, variant, {}), Error.None) {return}
		}
		union_type, union_error := retained_union_type(artifact, union_members)
		if !testing.expect_value(t, union_error, Error.None) {return}
		if index == 3 {nested = union_type}
		input.expected_type = union_type
		input.retention_owner = owner if index == 0 else 0
		value, error = check_retained_expression(input, &report)
		if index == 1 || index == 3 {
			testing.expect_value(t, error, Error.None)
			testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				expected := "Invalid type 'union {enum int {Missing}, enum int {Missing}}' for implicit selector expression '.Missing'"
				if index == 3 {expected = "Invalid type 'union {enum int {Other}, int}' for implicit selector expression '.Missing'"}
				testing.expect_value(t, messages[0].message, expected)
			}
			sink.message_count, sink.text_count = 0, 0
			continue
		}
		if index != 0 {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {return}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		testing.expect_value(t, value.type, enum_type)
		testing.expect_value(t, value.symbol, symbol)
		testing.expect_value(t, value.provenance, syntax.Node_Ref{2, nodes[1].span})
		count, count_error := retention_dependency_count(artifact)
		testing.expect_value(t, count_error, Error.None)
		testing.expect_value(t, count, 1)
		dependency, dependency_error := retention_dependency_at(artifact, 0)
		testing.expect_value(t, dependency_error, Error.None)
		testing.expect_value(t, dependency.symbol, symbol)
		testing.expect_value(t, dependency.owner, owner)
		testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Reference)
	}
	input.retention_owner = 0
	input.expected_type = reserved
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	nested_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, nested_members, enum_type, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, nested_members, nested, {}), Error.None) {return}
	input.expected_type, error = retained_union_type(artifact, nested_members)
	if !testing.expect_value(t, error, Error.None) {return}
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.type, enum_type)
	testing.expect_value(t, value.symbol, symbol)
	string_type, _ := retained_typed_basic(artifact, .String)
	anonymous_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, anonymous_members, base, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, anonymous_members, string_type, {}), Error.None) {return}
	input.expected_type, error = retained_union_type(artifact, anonymous_members)
	if !testing.expect_value(t, error, Error.None) {return}
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Invalid type 'union {int, string}' for implicit selector expression '.Missing'")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 9})
	}
	sink.message_count, sink.text_count = 0, 0
	named_members, _ := artifact_scope(artifact, scope, .Block)
	named_enum, named_enum_error := retained_enum_type(artifact, named_members, base, description)
	if !testing.expect_value(t, named_enum_error, Error.None) {return}
	named_value, named_value_error := artifact_distinct(artifact, named_enum)
	if !testing.expect_value(t, named_value_error, Error.None) {return}
	named_symbol, named_symbol_error := retained_enum_add(artifact, named_enum, named_value, "Missing", different, false, {}, description, context.allocator)
	if !testing.expect_value(t, named_symbol_error, Error.None) ||
	   !testing.expect_value(t, retained_enum_finish(artifact, named_enum), Error.None) {return}
	named_union_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, named_union_members, named_value, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, named_union_members, other, {}), Error.None) {return}
	input.expected_type, error = retained_union_type(artifact, named_union_members)
	if !testing.expect_value(t, error, Error.None) {return}
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Constant)
	testing.expect_value(t, value.type, named_value)
	testing.expect_value(t, value.symbol, named_symbol)
	ambiguous_union_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, ambiguous_union_members, enum_type, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, ambiguous_union_members, ambiguous, {}), Error.None) {return}
	ambiguous_union, union_error := retained_union_type(artifact, ambiguous_union_members)
	if !testing.expect_value(t, union_error, Error.None) {return}
	for example in ([?]struct {union_type: Type_ID, type_name: string}{
		{nested, "U"}, {ambiguous_union, "V"},
	}) {
		named_union, named_union_error := artifact_distinct(artifact, example.union_type)
		if !testing.expect_value(t, named_union_error, Error.None) {return}
		_, name_error := artifact_symbol(artifact, example.type_name, scope, .Type_Name, named_union, false, {})
		if !testing.expect_value(t, name_error, Error.None) {return}
		input.expected_type = named_union
		value, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			expected := "Invalid type 'U' for implicit selector expression '.Missing'"
			if example.type_name == "V" {expected = "Invalid type 'V' for implicit selector expression '.Missing'"}
			testing.expect_value(t, messages[0].message, expected)
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 9})
		}
		sink.message_count, sink.text_count = 0, 0
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		input.diagnostics = &sink
	}
	for nested_variant in ([2]Type_ID{nested, ambiguous_union}) {
		outer_members, _ := artifact_scope(artifact, scope, .Block)
		if !testing.expect_value(t, retained_union_add(artifact, outer_members, nested_variant, {}), Error.None) ||
		   !testing.expect_value(t, retained_union_add(artifact, outer_members, named_value, {}), Error.None) {return}
		input.expected_type, error = retained_union_type(artifact, outer_members)
		if !testing.expect_value(t, error, Error.None) {return}
		value, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.type, named_value)
		testing.expect_value(t, value.symbol, named_symbol)
	}
	unique_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, unique_members, enum_type, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, unique_members, other, {}), Error.None) {return}
	unique_union, unique_error := retained_union_type(artifact, unique_members)
	if !testing.expect_value(t, unique_error, Error.None) {return}
	outer_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, outer_members, unique_union, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, outer_members, named_value, {}), Error.None) {return}
	input.expected_type, error = retained_union_type(artifact, outer_members)
	if !testing.expect_value(t, error, Error.None) {return}
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	unbound_named, unbound_error := artifact_distinct(artifact, enum_type)
	if !testing.expect_value(t, unbound_error, Error.None) {return}
	input.expected_type = unbound_named
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	unbound_members, _ := artifact_scope(artifact, scope, .Block)
	if !testing.expect_value(t, retained_union_add(artifact, unbound_members, unbound_named, {}), Error.None) ||
	   !testing.expect_value(t, retained_union_add(artifact, unbound_members, other, {}), Error.None) {return}
	input.expected_type, error = retained_union_type(artifact, unbound_members)
	if !testing.expect_value(t, error, Error.None) {return}
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	for example in ([?]struct {kind: target.Basic_Kind, message: string}{
		{.Int, "Invalid type 'int' for implicit selector expression '.Missing'"},
		{.Bool, "Invalid type 'bool' for implicit selector expression '.Missing'"},
		{.U8, "Invalid type 'u8' for implicit selector expression '.Missing'"},
		{.F32, "Invalid type 'f32' for implicit selector expression '.Missing'"},
		{.String, "Invalid type 'string' for implicit selector expression '.Missing'"},
		{.Rawptr, "Invalid type 'rawptr' for implicit selector expression '.Missing'"},
		{.Any, "Invalid type 'any' for implicit selector expression '.Missing'"},
		{.Typeid, "Invalid type 'typeid' for implicit selector expression '.Missing'"},
	}) {
		input.expected_type, _ = retained_typed_basic(artifact, example.kind)
		value, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 9})
		}
		sink.message_count, sink.text_count = 0, 0
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		input.diagnostics = &sink
		sink.messages = messages[:0]
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Exhausted)
		testing.expect_value(t, sink.message_count, 0)
		sink.messages = messages[:]
	}
	named, named_error := artifact_distinct(artifact, base)
	if !testing.expect_value(t, named_error, Error.None) {return}
	input.expected_type = named
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	_, _ = artifact_symbol(artifact, "D", scope, .Type_Name, named, false, {})
	struct_members, _ := artifact_scope(artifact, scope, .Block)
	_, _ = artifact_symbol(artifact, "x", struct_members, .Variable, base, false, {})
	struct_type, _ := retained_struct_type(artifact, struct_members)
	_, _ = artifact_symbol(artifact, "S", scope, .Type_Name, struct_type, false, {})
	pointer, _ := artifact_pointer(artifact, base)
	array, _ := artifact_array(artifact, base, 2)
	slice, _ := artifact_slice(artifact, base)
	set, set_error := retained_enum_bit_set(artifact, enum_type, 0, description, context.allocator)
	if !testing.expect_value(t, set_error, Error.None) {return}
	distinct_set, _ := artifact_distinct(artifact, set)
	_, _ = artifact_symbol(artifact, "B", scope, .Type_Name, distinct_set, false, {})
	for example in ([?]struct {type: Type_ID, message: string}{
		{named, "Invalid type 'D' for implicit selector expression '.Missing'"},
		{struct_type, "Invalid type 'S' for implicit selector expression '.Missing'"},
		{pointer, "Invalid type '^int' for implicit selector expression '.Missing'"},
		{array, "Invalid type '[2]int' for implicit selector expression '.Missing'"},
		{slice, "Invalid type '[]int' for implicit selector expression '.Missing'"},
		{distinct_set, "Invalid type 'B' for implicit selector expression '.Missing'"},
	}) {
		input.expected_type = example.type
		value, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
		if testing.expect_value(t, sink.message_count, 1) {
			testing.expect_value(t, messages[0].message, example.message)
			testing.expect_value(t, messages[0].primary, source.Span{1, 2, 9})
		}
		sink.message_count, sink.text_count = 0, 0
		input.diagnostics = nil
		_, error = check_retained_expression(input, &report)
		testing.expect_value(t, error, Error.Uncovered_Construct)
		input.diagnostics = &sink
	}
	input.expected_type = 0
	value, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, value.mode, Addressing_Mode.Invalid)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Cannot determine type for implicit selector expression '.Missing'")
		testing.expect_value(t, messages[0].primary, source.Span{1, 2, 9})
	}
	input.diagnostics = nil
	_, error = check_retained_expression(input, &report)
	testing.expect_value(t, error, Error.Uncovered_Construct)
}
