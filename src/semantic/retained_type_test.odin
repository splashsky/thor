package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

@(test)
retained_type_resolves_recursive_names_through_wrappers :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "[]^T", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {1, 0, 1}, origin = 0},
		{kind = .Close_Bracket, span = {1, 1, 2}, origin = 1},
		{kind = .Pointer, span = {1, 2, 3}, origin = 2},
		{kind = .Identifier, span = {1, 3, 4}, origin = 3},
		{kind = .EOF, span = {1, 4, 4}, origin = 4},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 4}, tokens = {0, 5}},
		{kind = .Slice_Type, parent = 1, span = {1, 0, 4}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 2, span = {1, 0, 2}, tokens = {0, 2}},
		{kind = .Pointer_Type, parent = 2, span = {1, 2, 4}, tokens = {2, 4}},
		{kind = .Operator, parent = 4, span = {1, 2, 3}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 3, 4}, tokens = {3, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	named, named_error := artifact_reserve_named(artifact)
	if !testing.expect_value(t, named_error, Error.None) {return}
	_, symbol_error := artifact_symbol(artifact, "T", pkg, .Type_Name, named, false, {1, 3, 4})
	if !testing.expect_value(t, symbol_error, Error.None) {return}
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	report: Uncovered_Report
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	actual, resolve_error := retained_resolve_type(input, &report)
	testing.expect_value(t, resolve_error, Error.None)
	pointer, _ := artifact_pointer(artifact, named)
	expected, _ := artifact_slice(artifact, pointer)
	equal, equal_error := types_equal(artifact, actual, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, report.node_total, u64(0))
	multi_snapshot, multi_source_error := source.create_snapshot(2, "other.odin", "[^]T", context.allocator)
	if !testing.expect_value(t, multi_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&multi_snapshot)
	multi_tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {2, 0, 1}, origin = 0},
		{kind = .Pointer, span = {2, 1, 2}, origin = 1},
		{kind = .Close_Bracket, span = {2, 2, 3}, origin = 2},
		{kind = .Identifier, span = {2, 3, 4}, origin = 3},
		{kind = .EOF, span = {2, 4, 4}, origin = 4},
	}
	multi_nodes := [?]syntax.Node{
		{kind = .File, span = {2, 0, 4}, tokens = {0, 5}},
		{kind = .Multi_Pointer_Type, parent = 1, span = {2, 0, 4}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 2, span = {2, 0, 3}, tokens = {0, 3}},
		{kind = .Operator, parent = 3, span = {2, 1, 2}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {2, 3, 4}, tokens = {3, 4}},
	}
	multi_tree, multi_tree_error := syntax.create_tree(multi_snapshot, multi_tokens[:], multi_nodes[:], context.allocator)
	if !testing.expect_value(t, multi_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&multi_tree)
	multi_input := input
	multi_input.snapshot = multi_snapshot
	multi_input.tree = multi_tree
	multi_input.scope, _ = artifact_scope(artifact, pkg, .File)
	multi_actual, multi_error := retained_resolve_type(multi_input, &report)
	testing.expect_value(t, multi_error, Error.None)
	multi_expected, _ := artifact_multi_pointer(artifact, named)
	multi_equal, multi_equal_error := types_equal(artifact, multi_actual, multi_expected)
	testing.expect_value(t, multi_equal_error, Error.None)
	testing.expect(t, multi_equal)
	dynamic_snapshot, dynamic_source_error := source.create_snapshot(3, "dynamic.odin", "[dynamic]T", context.allocator)
	if !testing.expect_value(t, dynamic_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&dynamic_snapshot)
	dynamic_tokens := [?]syntax.Token{
		{kind = .Open_Bracket, span = {3, 0, 1}, origin = 0},
		{kind = .Kw_Dynamic, span = {3, 1, 8}, origin = 1},
		{kind = .Close_Bracket, span = {3, 8, 9}, origin = 2},
		{kind = .Identifier, span = {3, 9, 10}, origin = 3},
		{kind = .EOF, span = {3, 10, 10}, origin = 4},
	}
	dynamic_nodes := [?]syntax.Node{
		{kind = .File, span = {3, 0, 10}, tokens = {0, 5}},
		{kind = .Dynamic_Array_Type, parent = 1, span = {3, 0, 10}, tokens = {0, 4}},
		{kind = .Type_Parameters, parent = 2, span = {3, 0, 9}, tokens = {0, 3}},
		{kind = .Operator, parent = 3, span = {3, 1, 8}, tokens = {1, 2}},
		{kind = .Identifier_Expression, parent = 2, span = {3, 9, 10}, tokens = {3, 4}},
	}
	dynamic_tree, dynamic_tree_error := syntax.create_tree(dynamic_snapshot, dynamic_tokens[:], dynamic_nodes[:], context.allocator)
	if !testing.expect_value(t, dynamic_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&dynamic_tree)
	dynamic_input := input
	dynamic_input.snapshot = dynamic_snapshot
	dynamic_input.tree = dynamic_tree
	dynamic_input.scope, _ = artifact_scope(artifact, pkg, .File)
	dynamic_actual, dynamic_error := retained_resolve_type(dynamic_input, &report)
	testing.expect_value(t, dynamic_error, Error.None)
	dynamic_expected, _ := retained_dynamic_array(artifact, named)
	dynamic_equal, dynamic_equal_error := types_equal(artifact, dynamic_actual, dynamic_expected)
	testing.expect_value(t, dynamic_equal_error, Error.None)
	testing.expect(t, dynamic_equal)
	dynamic_slice, _ := artifact_slice(artifact, named)
	unequal, _ := types_equal(artifact, dynamic_actual, dynamic_slice)
	testing.expect(t, !unequal)
	size, alignment, extent_error := type_extent(artifact, dynamic_actual, target.windows_amd64())
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(40))
	testing.expect_value(t, alignment, u64(8))
	_, _ = artifact_symbol(artifact, "T", file, .Variable, 0, false, {1, 3, 4})
	_, shadowed_error := retained_resolve_type(input, &report)
	testing.expect_value(t, shadowed_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Identifier_Expression)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)], nodes[5].span)
}

@(test)
retained_type_resolves_nested_maps_and_rejects_unchecked_keys :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "map[K]map[P][]V", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Map, span = {1, 0, 3}, origin = 0},
		{kind = .Open_Bracket, span = {1, 3, 4}, origin = 1},
		{kind = .Identifier, span = {1, 4, 5}, origin = 2},
		{kind = .Close_Bracket, span = {1, 5, 6}, origin = 3},
		{kind = .Kw_Map, span = {1, 6, 9}, origin = 4},
		{kind = .Open_Bracket, span = {1, 9, 10}, origin = 5},
		{kind = .Identifier, span = {1, 10, 11}, origin = 6},
		{kind = .Close_Bracket, span = {1, 11, 12}, origin = 7},
		{kind = .Open_Bracket, span = {1, 12, 13}, origin = 8},
		{kind = .Close_Bracket, span = {1, 13, 14}, origin = 9},
		{kind = .Identifier, span = {1, 14, 15}, origin = 10},
		{kind = .EOF, span = {1, 15, 15}, origin = 11},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 15}, tokens = {0, 12}},
		{kind = .Map_Type, parent = 1, span = {1, 0, 15}, tokens = {0, 11}},
		{kind = .Operator, parent = 2, span = {1, 0, 3}, tokens = {0, 1}},
		{kind = .Type_Parameters, parent = 2, span = {1, 3, 6}, tokens = {1, 4}},
		{kind = .Identifier_Expression, parent = 4, span = {1, 4, 5}, tokens = {2, 3}},
		{kind = .Map_Type, parent = 2, span = {1, 6, 15}, tokens = {4, 11}},
		{kind = .Operator, parent = 6, span = {1, 6, 9}, tokens = {4, 5}},
		{kind = .Type_Parameters, parent = 6, span = {1, 9, 12}, tokens = {5, 8}},
		{kind = .Identifier_Expression, parent = 8, span = {1, 10, 11}, tokens = {6, 7}},
		{kind = .Slice_Type, parent = 6, span = {1, 12, 15}, tokens = {8, 11}},
		{kind = .Type_Parameters, parent = 10, span = {1, 12, 14}, tokens = {8, 10}},
		{kind = .Identifier_Expression, parent = 10, span = {1, 14, 15}, tokens = {10, 11}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	pointer, _ := artifact_pointer(artifact, integer)
	slice, _ := artifact_slice(artifact, integer)
	_, _ = artifact_symbol(artifact, "K", pkg, .Type_Name, integer, false, {1, 4, 5})
	_, _ = artifact_symbol(artifact, "P", pkg, .Type_Name, pointer, false, {1, 10, 11})
	_, _ = artifact_symbol(artifact, "V", pkg, .Type_Name, integer, false, {1, 14, 15})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	report: Uncovered_Report
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	actual, resolve_error := retained_resolve_type(input, &report)
	testing.expect_value(t, resolve_error, Error.None)
	inner, _ := artifact_map(artifact, pointer, slice)
	expected, _ := artifact_map(artifact, integer, inner)
	equal, equal_error := types_equal(artifact, actual, expected)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	testing.expect_value(t, report.node_total, u64(0))

	byte, _ := retained_typed_basic(artifact, .U8)
	enum_members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, enum_error := retained_enum_type(artifact, enum_members, byte, input.description)
	if !testing.expect_value(t, enum_error, Error.None) {return}
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	record_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", record_members, .Variable, integer, false, {})
	record, _ := retained_struct_type(artifact, record_members)
	bad_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", bad_members, .Variable, slice, false, {})
	bad_record, _ := retained_struct_type(artifact, bad_members)
	fields := [?]Retained_Bit_Field{{"x", byte, 1, {}}}
	bit_field_type, bit_field_error := retained_bit_field_type(artifact, byte, fields[:], input.description)
	if !testing.expect_value(t, bit_field_error, Error.None) {return}
	array, _ := artifact_array(artifact, integer, 2)
	empty_array, _ := artifact_array(artifact, integer, 0)
	string_type, _ := retained_typed_basic(artifact, .String)
	variants := [?]Type_ID{integer, string_type}
	union_type, union_error := retained_test_union(artifact, variants[:])
	if !testing.expect_value(t, union_error, Error.None) {return}
	bad_variants := [?]Type_ID{integer, slice}
	bad_union, bad_union_error := retained_test_union(artifact, bad_variants[:])
	if !testing.expect_value(t, bad_union_error, Error.None) {return}
	floating, _ := retained_typed_basic(artifact, .F32)
	raw_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", raw_members, .Variable, floating, false, {})
	bad_raw, bad_raw_error := retained_struct_type(artifact, raw_members, raw_union = true)
	if !testing.expect_value(t, bad_raw_error, Error.None) {return}
	for example in ([?]struct {key: Type_ID, covered: bool}{
		{enum_type, true}, {record, true}, {bit_field_type, true}, {array, true}, {union_type, true},
		{bad_record, false}, {empty_array, false}, {bad_union, false}, {bad_raw, false},
	}) {
		key_file, _ := artifact_scope(artifact, pkg, .File)
		_, _ = artifact_symbol(artifact, "K", key_file, .Type_Name, example.key, false, {1, 4, 5})
		key_input := input
		key_input.scope = key_file
		key_report: Uncovered_Report
		_, key_error := retained_resolve_type(key_input, &key_report)
		if example.covered {
			testing.expect_value(t, key_error, Error.None)
		} else {
			testing.expect_value(t, key_error, Error.Uncovered_Construct)
		}
	}
	incompatible := input.description
	incompatible.layout.basic.integer_32.align = 2
	covered, key_error := retained_map_key_covered(artifact, enum_type, incompatible)
	testing.expect_value(t, key_error, Error.None)
	testing.expect(t, !covered)

	bad_file, _ := artifact_scope(artifact, pkg, .File)
	_, _ = artifact_symbol(artifact, "K", bad_file, .Type_Name, slice, false, {1, 4, 5})
	input.scope = bad_file
	_, bad_error := retained_resolve_type(input, &report)
	testing.expect_value(t, bad_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Map_Type)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Map_Type)], nodes[1].span)

	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	recovered, recovered_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, recovered_error, Error.None) {return}
	info, info_error := type_info(artifact, recovered)
	testing.expect_value(t, info_error, Error.None)
	testing.expect_value(t, info.kind, Type_Kind.Map)
	testing.expect_value(t, info.elem_a, slice)
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), recovered, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 0, 15})
		testing.expect_value(t, messages[0].message, "Invalid type of a key for a map, got '[]int'")
	}
	composite, _ := artifact_array(artifact, slice, 2)
	composite_file, _ := artifact_scope(artifact, pkg, .File)
	_, _ = artifact_symbol(artifact, "K", composite_file, .Type_Name, composite, false, {1, 4, 5})
	input.scope = composite_file
	sink = Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	composite_map, composite_error := retained_resolve_type(input, &report)
	testing.expect_value(t, composite_error, Error.None)
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), composite_map, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].message, "Invalid type of a key for a map, got '[2][]int'")
	}

	_, _ = artifact_symbol(artifact, "V", bad_file, .Variable, 0, false, {1, 14, 15})
	input.scope = bad_file
	input.diagnostics = nil
	_, value_error := retained_resolve_type(input, &report)
	testing.expect_value(t, value_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Identifier_Expression)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Identifier_Expression)], nodes[11].span)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Map_Type)], u64(1))
}

@(test)
retained_type_resolves_plain_struct_fields :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input.odin", "struct {a: T, b: ^T}", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Open_Brace, span = {1, 7, 8}, origin = 1},
		{kind = .Identifier, span = {1, 8, 9}, origin = 2},
		{kind = .Colon, span = {1, 9, 10}, origin = 3},
		{kind = .Identifier, span = {1, 11, 12}, origin = 4},
		{kind = .Comma, span = {1, 12, 13}, origin = 5},
		{kind = .Identifier, span = {1, 14, 15}, origin = 6},
		{kind = .Colon, span = {1, 15, 16}, origin = 7},
		{kind = .Pointer, span = {1, 17, 18}, origin = 8},
		{kind = .Identifier, span = {1, 18, 19}, origin = 9},
		{kind = .Close_Brace, span = {1, 19, 20}, origin = 10},
		{kind = .EOF, span = {1, 20, 20}, origin = 11},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 20}, tokens = {0, 12}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 20}, tokens = {0, 11}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 7, 20}, tokens = {1, 11}},
		{kind = .Field_Declaration, parent = 4, span = {1, 8, 12}, tokens = {2, 5}},
		{kind = .Name_List, parent = 5, span = {1, 8, 9}, tokens = {2, 3}},
		{kind = .Name, parent = 6, span = {1, 8, 9}, tokens = {2, 3}},
		{kind = .Operator, parent = 5, span = {1, 9, 10}, tokens = {3, 4}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 11, 12}, tokens = {4, 5}},
		{kind = .Field_Declaration, parent = 4, span = {1, 14, 19}, tokens = {6, 10}},
		{kind = .Name_List, parent = 10, span = {1, 14, 15}, tokens = {6, 7}},
		{kind = .Name, parent = 11, span = {1, 14, 15}, tokens = {6, 7}},
		{kind = .Operator, parent = 10, span = {1, 15, 16}, tokens = {7, 8}},
		{kind = .Pointer_Type, parent = 10, span = {1, 17, 19}, tokens = {8, 10}},
		{kind = .Operator, parent = 14, span = {1, 17, 18}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 14, span = {1, 18, 19}, tokens = {9, 10}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	integer, _ := retained_typed_basic(artifact, .Int)
	_, _ = artifact_symbol(artifact, "T", pkg, .Type_Name, integer, false, {1, 11, 12})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	report: Uncovered_Report
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	first, first_error := retained_resolve_type(input, &report)
	second, second_error := retained_resolve_type(input, &report)
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, second_error, Error.None)
	equal, equal_error := types_equal(artifact, first, second)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	named_a, _ := artifact_reserve_named(artifact)
	named_b, _ := artifact_reserve_named(artifact)
	testing.expect_value(t, artifact_complete_named(artifact, named_a, first), Error.None)
	testing.expect_value(t, artifact_complete_named(artifact, named_b, second), Error.None)
	equal, equal_error = types_equal(artifact, named_a, named_b)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	size, alignment, extent_error := type_extent(artifact, first, input.description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(16))
	testing.expect_value(t, alignment, u64(8))
	other_scope, _ := artifact_scope(artifact, file, .Block)
	pointer, _ := artifact_pointer(artifact, integer)
	_, _ = artifact_symbol(artifact, "b", other_scope, .Variable, integer, false, {})
	_, _ = artifact_symbol(artifact, "a", other_scope, .Variable, pointer, false, {})
	other, _ := retained_struct_type(artifact, other_scope)
	equal, equal_error = types_equal(artifact, first, other)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	other_scope, _ = artifact_scope(artifact, file, .Block)
	_, _ = artifact_symbol(artifact, "a", other_scope, .Variable, integer, false, {})
	_, _ = artifact_symbol(artifact, "b", other_scope, .Variable, integer, false, {})
	other, _ = retained_struct_type(artifact, other_scope)
	equal, equal_error = types_equal(artifact, first, other)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	testing.expect_value(t, report.node_total, u64(0))

	duplicate_snapshot, duplicate_source_error := source.create_snapshot(1, "duplicate.odin", "struct {a: T, a: ^T}", context.allocator)
	if !testing.expect_value(t, duplicate_source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&duplicate_snapshot)
	duplicate_tree, duplicate_tree_error := syntax.create_tree(duplicate_snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, duplicate_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&duplicate_tree)
	input.snapshot = duplicate_snapshot
	input.tree = duplicate_tree
	_, duplicate_error := retained_resolve_type(input, &report)
	testing.expect_value(t, duplicate_error, Error.Uncovered_Construct)
	testing.expect_value(t, report.node_counts[int(syntax.Kind.Name)], u64(1))
	testing.expect_value(t, report.node_first[int(syntax.Kind.Name)], nodes[11].span)

	legacy_artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&legacy_artifact)
	legacy_scope, _ := artifact_scope(legacy_artifact, 0, .Block)
	legacy_integer, _ := artifact_integer(legacy_artifact, true, 0)
	_, _ = artifact_symbol(legacy_artifact, "a", legacy_scope, .Variable, legacy_integer, false, {})
	_, _ = retained_struct_type(legacy_artifact, legacy_scope)
	testing.expect_value(t, publish_artifact(legacy_artifact), Error.Invalid_Kind)
}
