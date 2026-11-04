package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_empty_no_nil_union_rejects_alignment :: proc(t: ^testing.T) {
	text := "union #no_nil #align(4) {}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Union, span = {1, 0, 5}},
		{kind = .Hash, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 7, 13}},
		{kind = .Hash, span = {1, 14, 15}},
		{kind = .Identifier, span = {1, 15, 20}},
		{kind = .Open_Paren, span = {1, 20, 21}},
		{kind = .Integer, span = {1, 21, 22}},
		{kind = .Close_Paren, span = {1, 22, 23}},
		{kind = .Open_Brace, span = {1, 24, 25}},
		{kind = .Close_Brace, span = {1, 25, 26}},
		{kind = .EOF, span = {1, 26, 26}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 26}, tokens = {0, 11}},
		{kind = .Union_Type, parent = 1, span = {1, 0, 26}, tokens = {0, 10}},
		{kind = .Operator, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 6, 23}, tokens = {1, 8}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 6, 13}, tokens = {1, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 7, 13}, tokens = {2, 3}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 14, 23}, tokens = {3, 8}},
		{kind = .Operator, parent = 8, span = {1, 14, 15}, tokens = {3, 4}},
		{kind = .Name, parent = 8, span = {1, 15, 20}, tokens = {4, 5}},
		{kind = .Parenthesized_Expression, parent = 8, span = {1, 20, 23}, tokens = {5, 8}},
		{kind = .Literal_Expression, parent = 11, span = {1, 21, 22}, tokens = {6, 7}},
		{kind = .Field_List, parent = 2, span = {1, 24, 26}, tokens = {8, 10}},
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
	scope, _ := artifact_scope(artifact, 0, .File)
	digits := [?]u8{4}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
		number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
	}
	report: Uncovered_Report
	_, no_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [160]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.retained_union_align, u64(0))
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 5})
		testing.expect_value(t, messages[0].message, "A union with #no_nil must have at least 2 variants")
		testing.expect_value(t, messages[1].primary, source.Span{1, 20, 23})
		testing.expect_value(t, messages[1].message, "An empty union cannot have a custom alignment")
	}
	bad_snapshot, bad_source_error := source.create_snapshot(1, "input.odin", "union #no_nil #align(3) {}", context.allocator)
	if !testing.expect_value(t, bad_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&bad_snapshot)
	bad_tree, bad_tree_error := syntax.create_tree(bad_snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, bad_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&bad_tree)
	digits[0] = 3
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.tree, input.snapshot = bad_tree, bad_snapshot
	_, bad_error := retained_resolve_type(input, &report)
	testing.expect_value(t, bad_error, Error.None)
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].message, "A union with #no_nil must have at least 2 variants")
		testing.expect_value(t, messages[1].message, "#align must be a power of 2, got 3")
	}
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = 1}
	_, limit_error := retained_resolve_type(input, &report)
	testing.expect_value(t, limit_error, Error.Diagnostic_Limit)
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "A union with #no_nil must have at least 2 variants")
	}
}

@(test)
retained_union_no_nil_requires_two_variants :: proc(t: ^testing.T) {
	text := "union #no_nil {u32}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Union, span = {1, 0, 5}},
		{kind = .Hash, span = {1, 6, 7}},
		{kind = .Identifier, span = {1, 7, 13}},
		{kind = .Open_Brace, span = {1, 14, 15}},
		{kind = .Identifier, span = {1, 15, 18}},
		{kind = .Close_Brace, span = {1, 18, 19}},
		{kind = .EOF, span = {1, 19, 19}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 19}, tokens = {0, 7}},
		{kind = .Union_Type, parent = 1, span = {1, 0, 19}, tokens = {0, 6}},
		{kind = .Operator, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 6, 13}, tokens = {1, 3}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 6, 13}, tokens = {1, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 7, 13}, tokens = {2, 3}},
		{kind = .Field_List, parent = 2, span = {1, 14, 19}, tokens = {3, 6}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 15, 18}, tokens = {4, 5}},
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
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, no_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.retained_union_nil, Nil_Policy.No_Nil)
	testing.expect_value(t, count_variants((^Artifact_Data)(artifact), info.members), 1)
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 19})
		testing.expect_value(t, messages[0].message, "A union with #no_nil must have at least 2 variants")
	}
}

// Reference: m3_retained_union_shared_nil_elements.
@(test)
retained_union_reports_each_non_nil_variant :: proc(t: ^testing.T) {
	text := "union #shared_nil {int,bool,^u8}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Union, span = {1, 0, 5}, origin = 0},
		{kind = .Hash, span = {1, 6, 7}, origin = 1},
		{kind = .Identifier, span = {1, 7, 17}, origin = 2},
		{kind = .Open_Brace, span = {1, 18, 19}, origin = 3},
		{kind = .Identifier, span = {1, 19, 22}, origin = 4},
		{kind = .Comma, span = {1, 22, 23}, origin = 5},
		{kind = .Identifier, span = {1, 23, 27}, origin = 6},
		{kind = .Comma, span = {1, 27, 28}, origin = 7},
		{kind = .Pointer, span = {1, 28, 29}, origin = 8},
		{kind = .Identifier, span = {1, 29, 31}, origin = 9},
		{kind = .Close_Brace, span = {1, 31, 32}, origin = 10},
		{kind = .EOF, span = {1, 32, 32}, origin = 11},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 32}, tokens = {0, 12}},
		{kind = .Union_Type, parent = 1, span = {1, 0, 32}, tokens = {0, 11}},
		{kind = .Operator, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 6, 17}, tokens = {1, 3}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 6, 17}, tokens = {1, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 7, 17}, tokens = {2, 3}},
		{kind = .Field_List, parent = 2, span = {1, 18, 32}, tokens = {3, 11}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 19, 22}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 23, 27}, tokens = {6, 7}},
		{kind = .Pointer_Type, parent = 8, span = {1, 28, 31}, tokens = {8, 10}},
		{kind = .Operator, parent = 11, span = {1, 28, 29}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 29, 31}, tokens = {9, 10}},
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
	scope, _ := artifact_scope(artifact, universe, .File)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.retained_union_nil, Nil_Policy.Shared_Nil)
	testing.expect_value(t, count_variants((^Artifact_Data)(artifact), info.members), 3)
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 2) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 19, 22})
		testing.expect_value(t, messages[0].message, "Each variant of a union with #shared_nil must have a 'nil' value, got int")
		testing.expect_value(t, messages[1].primary, source.Span{1, 23, 27})
		testing.expect_value(t, messages[1].message, "Each variant of a union with #shared_nil must have a 'nil' value, got bool")
	}
}

@(private="package", require_results)
retained_test_union :: proc(artifact: Artifact, variants: []Type_ID, nil_policy := Nil_Policy.Tagged, alignment: u64 = 0, description := target.Description{}) -> (Type_ID, Error) {
	members, error := artifact_scope(artifact, 0, .Block)
	if error != .None {return 0, error}
	for variant in variants {
		if add_error := retained_union_add(artifact, members, variant, {}); add_error != .None {
			return 0, add_error
		}
	}
	return retained_union_type(artifact, members, nil_policy, alignment, description)
}

@(test)
retained_union_custom_alignment_and_identity :: proc(t: ^testing.T) {
	for natural_alignment in ([?]u16{2, 4}) {
		description := target.windows_amd64()
		description.layout.basic.integer_32.align = natural_alignment
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		u32_type, _ := retained_typed_basic(artifact, .U32)
		u8_type, _ := retained_typed_basic(artifact, .U8)
		variants := []Type_ID{u32_type, u8_type}
		plain, _ := retained_test_union(artifact, variants)
		natural, natural_error := retained_test_union(artifact, variants, alignment = u64(natural_alignment), description = description)
		if !testing.expect_value(t, natural_error, Error.None) {return}
		one, one_error := retained_test_union(artifact, variants, alignment = 1, description = description)
		if !testing.expect_value(t, one_error, Error.None) {return}
		wide, wide_error := retained_test_union(artifact, variants, .No_Nil, 16, description)
		if !testing.expect_value(t, wide_error, Error.None) {return}
		equal, equal_error := types_equal(artifact, plain, natural)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
		equal, equal_error = types_equal(artifact, plain, one)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, !equal)
		size, alignment, extent_error := type_extent(artifact, one, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(5))
		testing.expect_value(t, alignment, u64(1))
		size, alignment, extent_error = type_extent(artifact, wide, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(16))
		testing.expect_value(t, alignment, u64(16))
		pointer, _ := artifact_pointer(artifact, u8_type)
		pointer_union, pointer_error := retained_test_union(artifact, []Type_ID{pointer}, alignment = 16, description = description)
		if !testing.expect_value(t, pointer_error, Error.None) {return}
		size, alignment, extent_error = type_extent(artifact, pointer_union, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(16))
		testing.expect_value(t, alignment, u64(16))
		alternate := description
		alternate.layout.basic.integer_32.align = 1
		_, _, extent_error = type_extent(artifact, one, alternate)
		testing.expect_value(t, extent_error, Error.Invalid_Kind)
		_, mismatch_error := retained_test_union(artifact, variants, alignment = 4, description = alternate)
		testing.expect_value(t, mismatch_error, Error.Invalid_Kind)
		_, invalid_error := retained_test_union(artifact, variants, alignment = 3, description = description)
		testing.expect_value(t, invalid_error, Error.Invalid_Value)
		_, too_large_error := retained_test_union(artifact, variants, alignment = 1 << 28, description = description)
		testing.expect_value(t, too_large_error, Error.Invalid_Value)
		limit, limit_error := retained_test_union(artifact, variants, alignment = 1 << 27, description = description)
		if !testing.expect_value(t, limit_error, Error.None) {return}
		size, alignment, extent_error = type_extent(artifact, limit, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(1 << 27))
		testing.expect_value(t, alignment, u64(1 << 27))
		_, empty_error := retained_test_union(artifact, nil, alignment = 4, description = description)
		testing.expect_value(t, empty_error, Error.Invalid_Value)
	}
}

@(test)
retained_union_nil_policies :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	pointer, _ := artifact_pointer(artifact, integer)
	multi_pointer, _ := artifact_multi_pointer(artifact, integer)
	plain, _ := retained_test_union(artifact, []Type_ID{pointer, multi_pointer})
	no_nil, no_nil_error := retained_test_union(artifact, []Type_ID{pointer, multi_pointer}, .No_Nil)
	shared, shared_error := retained_test_union(artifact, []Type_ID{pointer, multi_pointer}, .Shared_Nil)
	testing.expect_value(t, no_nil_error, Error.None)
	testing.expect_value(t, shared_error, Error.None)
	same_shared, _ := retained_test_union(artifact, []Type_ID{pointer, multi_pointer}, .Shared_Nil)
	equal, _ := types_equal(artifact, shared, same_shared)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, plain, no_nil)
	testing.expect(t, !equal)
	equal, _ = types_equal(artifact, plain, shared)
	testing.expect(t, !equal)
	for id in ([]Type_ID{plain, no_nil, shared}) {
		size, alignment, extent_error := type_extent(artifact, id, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(16))
		testing.expect_value(t, alignment, u64(8))
	}
	_, one_error := retained_test_union(artifact, []Type_ID{pointer}, .No_Nil)
	testing.expect_value(t, one_error, Error.Invalid_Value)
	_, value_error := retained_test_union(artifact, []Type_ID{pointer, integer}, .Shared_Nil)
	testing.expect_value(t, value_error, Error.Invalid_Value)
	_, nested_error := retained_test_union(artifact, []Type_ID{no_nil}, .Shared_Nil)
	testing.expect_value(t, nested_error, Error.Invalid_Value)
	_, nested_ok := retained_test_union(artifact, []Type_ID{shared}, .Shared_Nil)
	testing.expect_value(t, nested_ok, Error.None)
	enum_scope, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, enum_scope, integer, description)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	_, enum_ok := retained_test_union(artifact, []Type_ID{enum_type}, .Shared_Nil)
	testing.expect_value(t, enum_ok, Error.None)
	distinct_pointer, _ := artifact_distinct(artifact, pointer)
	_, distinct_ok := retained_test_union(artifact, []Type_ID{distinct_pointer}, .Shared_Nil)
	testing.expect_value(t, distinct_ok, Error.None)
}

@(test)
retained_union_identity_and_layout :: proc(t: ^testing.T) {
	artifact, error := create_artifact(context.allocator)
	if !testing.expect_value(t, error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	first, first_error := retained_test_union(artifact, []Type_ID{u32_type, u8_type})
	if !testing.expect_value(t, first_error, Error.None) {return}
	second, _ := retained_test_union(artifact, []Type_ID{u32_type, u8_type})
	reordered, _ := retained_test_union(artifact, []Type_ID{u8_type, u32_type})
	equal, _ := types_equal(artifact, first, second)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, first, reordered)
	testing.expect(t, !equal)
	named_first, _ := artifact_reserve_named(artifact)
	named_second, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, named_first, first), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, named_second, second), Error.None)
	equal, _ = types_equal(artifact, named_first, named_second)
	testing.expect(t, !equal)
	_, duplicate := retained_test_union(artifact, []Type_ID{u32_type, u32_type})
	testing.expect_value(t, duplicate, Error.Invalid_Value)
	pointer, _ := artifact_pointer(artifact, u32_type)
	pointer_union, _ := retained_test_union(artifact, []Type_ID{pointer})
	size, alignment, extent_error := type_extent(artifact, pointer_union, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	rawptr, _ := retained_typed_basic(artifact, .Rawptr)
	raw_union, _ := retained_test_union(artifact, []Type_ID{rawptr})
	size, alignment, extent_error = type_extent(artifact, raw_union, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(8))
	testing.expect_value(t, alignment, u64(8))
	array, _ := artifact_array(artifact, u8_type, 7)
	tagged, _ := retained_test_union(artifact, []Type_ID{array, u32_type})
	size, alignment, extent_error = type_extent(artifact, tagged, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(12))
	testing.expect_value(t, alignment, u64(4))
	empty, _ := retained_test_union(artifact, nil)
	size, alignment, extent_error = type_extent(artifact, empty, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(0))
	testing.expect_value(t, alignment, u64(1))
}

@(test)
retained_type_resolves_union_nil_tag :: proc(t: ^testing.T) {
	text := "union #no_nil {u32, ^u8}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Union, span = {1, 0, 5}, origin = 0},
		{kind = .Hash, span = {1, 6, 7}, origin = 1},
		{kind = .Identifier, span = {1, 7, 13}, origin = 2},
		{kind = .Open_Brace, span = {1, 14, 15}, origin = 3},
		{kind = .Identifier, span = {1, 15, 18}, origin = 4},
		{kind = .Comma, span = {1, 18, 19}, origin = 5},
		{kind = .Pointer, span = {1, 20, 21}, origin = 6},
		{kind = .Identifier, span = {1, 21, 23}, origin = 7},
		{kind = .Close_Brace, span = {1, 23, 24}, origin = 8},
		{kind = .EOF, span = {1, 24, 24}, origin = 9},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 24}, tokens = {0, 10}},
		{kind = .Union_Type, parent = 1, span = {1, 0, 24}, tokens = {0, 9}},
		{kind = .Operator, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 6, 13}, tokens = {1, 3}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 6, 13}, tokens = {1, 3}},
		{kind = .Operator, parent = 5, span = {1, 6, 7}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 7, 13}, tokens = {2, 3}},
		{kind = .Field_List, parent = 2, span = {1, 14, 24}, tokens = {3, 9}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 15, 18}, tokens = {4, 5}},
		{kind = .Pointer_Type, parent = 8, span = {1, 20, 23}, tokens = {6, 8}},
		{kind = .Operator, parent = 10, span = {1, 20, 21}, tokens = {6, 7}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 21, 23}, tokens = {7, 8}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "u32", scope, .Type_Name, u32_type, false, {1, 15, 18})
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {1, 21, 23})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	pointer, _ := artifact_pointer(artifact, u8_type)
	expected, expected_error := retained_test_union(artifact, []Type_ID{u32_type, pointer}, .No_Nil)
	if !testing.expect_value(t, expected_error, Error.None) {return}
	equal, equal_error := types_equal(artifact, resolved, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	operand, expression_error := check_retained_expression(input, &report)
	testing.expect_value(t, expression_error, Error.None)
	testing.expect_value(t, operand.mode, Addressing_Mode.Type)
	equal, equal_error = types_equal(artifact, operand.type, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, operand.provenance, syntax.Node_Ref{2, {1, 0, 24}})
	testing.expect_value(t, report.node_total, u64(0))
}

@(test)
retained_type_resolves_union_variants :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "union {u32, ^u8}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Union, span = {1, 0, 5}, origin = 0},
		{kind = .Open_Brace, span = {1, 6, 7}, origin = 1},
		{kind = .Identifier, span = {1, 7, 10}, origin = 2},
		{kind = .Comma, span = {1, 10, 11}, origin = 3},
		{kind = .Pointer, span = {1, 12, 13}, origin = 4},
		{kind = .Identifier, span = {1, 13, 15}, origin = 5},
		{kind = .Close_Brace, span = {1, 15, 16}, origin = 6},
		{kind = .EOF, span = {1, 16, 16}, origin = 7},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 8}},
		{kind = .Union_Type, parent = 1, span = {1, 0, 16}, tokens = {0, 7}},
		{kind = .Operator, parent = 2, span = {1, 0, 5}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 6, 16}, tokens = {1, 7}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 7, 10}, tokens = {2, 3}},
		{kind = .Pointer_Type, parent = 4, span = {1, 12, 15}, tokens = {4, 6}},
		{kind = .Operator, parent = 6, span = {1, 12, 13}, tokens = {4, 5}},
		{kind = .Identifier_Expression, parent = 6, span = {1, 13, 15}, tokens = {5, 6}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	_, _ = artifact_symbol(artifact, "u32", scope, .Type_Name, u32_type, false, {1, 7, 10})
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {1, 13, 15})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	pointer, _ := artifact_pointer(artifact, u8_type)
	expected, expected_error := retained_test_union(artifact, []Type_ID{u32_type, pointer})
	if !testing.expect_value(t, expected_error, Error.None) {return}
	equal, equal_error := types_equal(artifact, resolved, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, report.node_total, u64(0))
	duplicate_scope, _ := artifact_scope(artifact, 0, .File)
	_, _ = artifact_symbol(artifact, "u32", duplicate_scope, .Type_Name, pointer, false, {1, 7, 10})
	_, _ = artifact_symbol(artifact, "u8", duplicate_scope, .Type_Name, u8_type, false, {1, 13, 15})
	input.scope = duplicate_scope
	_, duplicate_error := retained_resolve_type(input, &report)
	testing.expect_value(t, duplicate_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Pointer_Type)], u64(1))
}
