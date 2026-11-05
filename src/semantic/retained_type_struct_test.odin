package semantic

import "../diagnostic"
import "../literal"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_poly_align_nonconstant and its wrapped form.
@(test)
retained_alignment_rejects_runtime_values :: proc(t: ^testing.T) {
	text := "#align(x)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 6}},
		{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 8}},
		{kind = .Close_Paren, span = {1, 8, 9}}, {kind = .EOF, span = {1, 9, 9}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 9}, tokens = {0, 6}},
		{kind = .Aggregate_Tag, parent = 1, span = {1, 0, 9}, tokens = {0, 5}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 6}, tokens = {1, 2}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 6, 9}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 7, 8}, tokens = {3, 4}},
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
	scope, _ := artifact_scope(artifact, pkg, .File)
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
	integer, integer_error := retained_typed_basic(artifact, .Int)
	if !testing.expect_value(t, integer_error, Error.None) {return}
	variable, variable_error := artifact_symbol(artifact, "x", pkg, .Variable, integer, false, {1, 7, 8})
	if !testing.expect_value(t, variable_error, Error.None) {return}
	testing.expect_value(t, retained_register_resolved_entity(checker, variable, .Variable), Error.None)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	_, no_sink := retained_aggregate_alignment(input, 2, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	alignment, error := retained_aggregate_alignment(input, 2, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, alignment, u64(0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 6, 9})
		testing.expect_value(t, messages[0].message, "#align must be a constant")
	}
}

@(test)
retained_alignment_rejects_boolean_constant :: proc(t: ^testing.T) {
	text := "#align(true)"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Hash, span = {1, 0, 1}}, {kind = .Identifier, span = {1, 1, 6}},
		{kind = .Open_Paren, span = {1, 6, 7}}, {kind = .Identifier, span = {1, 7, 11}},
		{kind = .Close_Paren, span = {1, 11, 12}}, {kind = .EOF, span = {1, 12, 12}},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 12}, tokens = {0, 6}},
		{kind = .Aggregate_Tag, parent = 1, span = {1, 0, 12}, tokens = {0, 5}},
		{kind = .Operator, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
		{kind = .Name, parent = 2, span = {1, 1, 6}, tokens = {1, 2}},
		{kind = .Parenthesized_Expression, parent = 2, span = {1, 6, 12}, tokens = {2, 5}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 7, 11}, tokens = {3, 4}},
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
	_, no_sink := retained_aggregate_alignment(input, 2, &report)
	testing.expect_value(t, no_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	alignment, error := retained_aggregate_alignment(input, 2, &report)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, alignment, u64(0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 6, 12})
		testing.expect_value(t, messages[0].message, "#align must be an integer")
	}
}

// Reference: m3_retained_struct_packed_align.
@(test)
retained_packed_struct_ignores_conflicting_alignment_expression :: proc(t: ^testing.T) {
	text := "struct #packed #align(missing) {a:u8}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Hash, span = {1, 7, 8}, origin = 1},
		{kind = .Identifier, span = {1, 8, 14}, origin = 2},
		{kind = .Hash, span = {1, 15, 16}, origin = 3},
		{kind = .Identifier, span = {1, 16, 21}, origin = 4},
		{kind = .Open_Paren, span = {1, 21, 22}, origin = 5},
		{kind = .Identifier, span = {1, 22, 29}, origin = 6},
		{kind = .Close_Paren, span = {1, 29, 30}, origin = 7},
		{kind = .Open_Brace, span = {1, 31, 32}, origin = 8},
		{kind = .Identifier, span = {1, 32, 33}, origin = 9},
		{kind = .Colon, span = {1, 33, 34}, origin = 10},
		{kind = .Identifier, span = {1, 34, 36}, origin = 11},
		{kind = .Close_Brace, span = {1, 36, 37}, origin = 12},
		{kind = .EOF, span = {1, 37, 37}, origin = 13},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 37}, tokens = {0, 14}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 37}, tokens = {0, 13}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 7, 30}, tokens = {1, 8}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 7, 14}, tokens = {1, 3}},
		{kind = .Operator, parent = 5, span = {1, 7, 8}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 8, 14}, tokens = {2, 3}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 15, 30}, tokens = {3, 8}},
		{kind = .Operator, parent = 8, span = {1, 15, 16}, tokens = {3, 4}},
		{kind = .Name, parent = 8, span = {1, 16, 21}, tokens = {4, 5}},
		{kind = .Parenthesized_Expression, parent = 8, span = {1, 21, 30}, tokens = {5, 8}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 22, 29}, tokens = {6, 7}},
		{kind = .Field_List, parent = 2, span = {1, 31, 37}, tokens = {8, 13}},
		{kind = .Field_Declaration, parent = 13, span = {1, 32, 36}, tokens = {9, 12}},
		{kind = .Name_List, parent = 14, span = {1, 32, 33}, tokens = {9, 10}},
		{kind = .Name, parent = 15, span = {1, 32, 33}, tokens = {9, 10}},
		{kind = .Operator, parent = 14, span = {1, 33, 34}, tokens = {10, 11}},
		{kind = .Identifier_Expression, parent = 14, span = {1, 34, 36}, tokens = {11, 12}},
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
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	resolved, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	info, info_error := type_info(artifact, resolved)
	testing.expect_value(t, info_error, Error.None)
	testing.expect(t, info.retained_struct_packed)
	testing.expect_value(t, info.retained_struct_align, u64(0))
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), resolved, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 21, 30})
		testing.expect_value(t, messages[0].message, "'#align' cannot be applied with '#packed'")
	}
}

@(test)
retained_type_resolves_packed_raw_struct :: proc(t: ^testing.T) {
	text := "struct #packed #raw_union {a:u8,b:u32}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Hash, span = {1, 7, 8}, origin = 1},
		{kind = .Identifier, span = {1, 8, 14}, origin = 2},
		{kind = .Hash, span = {1, 15, 16}, origin = 3},
		{kind = .Identifier, span = {1, 16, 25}, origin = 4},
		{kind = .Open_Brace, span = {1, 26, 27}, origin = 5},
		{kind = .Identifier, span = {1, 27, 28}, origin = 6},
		{kind = .Colon, span = {1, 28, 29}, origin = 7},
		{kind = .Identifier, span = {1, 29, 31}, origin = 8},
		{kind = .Comma, span = {1, 31, 32}, origin = 9},
		{kind = .Identifier, span = {1, 32, 33}, origin = 10},
		{kind = .Colon, span = {1, 33, 34}, origin = 11},
		{kind = .Identifier, span = {1, 34, 37}, origin = 12},
		{kind = .Close_Brace, span = {1, 37, 38}, origin = 13},
		{kind = .EOF, span = {1, 38, 38}, origin = 14},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 38}, tokens = {0, 15}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 38}, tokens = {0, 14}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 7, 25}, tokens = {1, 5}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 7, 14}, tokens = {1, 3}},
		{kind = .Operator, parent = 5, span = {1, 7, 8}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 8, 14}, tokens = {2, 3}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 15, 25}, tokens = {3, 5}},
		{kind = .Operator, parent = 8, span = {1, 15, 16}, tokens = {3, 4}},
		{kind = .Name, parent = 8, span = {1, 16, 25}, tokens = {4, 5}},
		{kind = .Field_List, parent = 2, span = {1, 26, 38}, tokens = {5, 14}},
		{kind = .Field_Declaration, parent = 11, span = {1, 27, 31}, tokens = {6, 9}},
		{kind = .Name_List, parent = 12, span = {1, 27, 28}, tokens = {6, 7}},
		{kind = .Name, parent = 13, span = {1, 27, 28}, tokens = {6, 7}},
		{kind = .Operator, parent = 12, span = {1, 28, 29}, tokens = {7, 8}},
		{kind = .Identifier_Expression, parent = 12, span = {1, 29, 31}, tokens = {8, 9}},
		{kind = .Field_Declaration, parent = 11, span = {1, 32, 37}, tokens = {10, 13}},
		{kind = .Name_List, parent = 17, span = {1, 32, 33}, tokens = {10, 11}},
		{kind = .Name, parent = 18, span = {1, 32, 33}, tokens = {10, 11}},
		{kind = .Operator, parent = 17, span = {1, 33, 34}, tokens = {11, 12}},
		{kind = .Identifier_Expression, parent = 17, span = {1, 34, 37}, tokens = {12, 13}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	_, _ = artifact_symbol(artifact, "u8", scope, .Type_Name, u8_type, false, {1, 29, 31})
	_, _ = artifact_symbol(artifact, "u32", scope, .Type_Name, u32_type, false, {1, 34, 37})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	description := target.windows_amd64()
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	data := (^Artifact_Data)(artifact)
	members := data.types[int(resolved) - 1].members
	field := scope_member(data, members, "b", false)
	if !testing.expect(t, field != 0) {return}
	plain, _ := retained_struct_type(artifact, members)
	packed, _ := retained_struct_type(artifact, members, true)
	raw, _ := retained_struct_type(artifact, members, false, true)
	for example in ([?]struct {id: Type_ID, size, alignment, offset: u64}{
		{plain, 8, 4, 4},
		{packed, 5, 1, 1},
		{raw, 4, 4, 0},
		{resolved, 4, 1, 0},
	}) {
		size, alignment, extent_error := type_extent(artifact, example.id, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, example.size)
		testing.expect_value(t, alignment, example.alignment)
		offset, offset_error := field_offset(artifact, example.id, field, description)
		testing.expect_value(t, offset_error, Error.None)
		testing.expect_value(t, offset, example.offset)
	}
	equal, _ := types_equal(artifact, plain, packed)
	testing.expect(t, !equal)
	equal, _ = types_equal(artifact, raw, resolved)
	testing.expect(t, !equal)
	twin, twin_error := retained_resolve_type(input, &report)
	testing.expect_value(t, twin_error, Error.None)
	equal, _ = types_equal(artifact, resolved, twin)
	testing.expect(t, equal)
	named, _ := artifact_distinct(artifact, resolved)
	location, location_error := struct_field_location(artifact, named, "b", description)
	testing.expect_value(t, location_error, Error.None)
	testing.expect(t, location.found && !location.embedded)
	testing.expect_value(t, location.offset, u64(0))
	testing.expect_value(t, report.node_total, u64(0))
}

@(test)
retained_struct_simple_and_all_or_none :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	integer, _ := retained_typed_basic(artifact, .Int)
	floating, _ := retained_typed_basic(artifact, .F32)
	members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, integer, false, {})
	_, _ = artifact_symbol(artifact, "y", members, .Variable, floating, false, {})
	plain, _ := retained_struct_type(artifact, members)
	simple, simple_error := retained_struct_type(artifact, members, simple = true)
	all, all_error := retained_struct_type(artifact, members, all_or_none = true)
	both, both_error := retained_struct_type(artifact, members, all_or_none = true, simple = true)
	testing.expect_value(t, simple_error, Error.None)
	testing.expect_value(t, all_error, Error.None)
	testing.expect_value(t, both_error, Error.None)
	equal, _ := types_equal(artifact, plain, simple)
	testing.expect(t, equal)
	equal, _ = types_equal(artifact, plain, all)
	testing.expect(t, !equal)
	equal, _ = types_equal(artifact, all, both)
	testing.expect(t, equal)
	info, info_error := type_info(artifact, both)
	testing.expect_value(t, info_error, Error.None)
	testing.expect(t, info.retained_struct_all_or_none && info.retained_struct_simple)
	_, conflict := retained_struct_type(artifact, members, raw_union = true, all_or_none = true)
	testing.expect_value(t, conflict, Error.Invalid_Value)
	text, _ := retained_typed_basic(artifact, .String)
	bad_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "text", bad_members, .Variable, text, false, {})
	_, invalid := retained_struct_type(artifact, bad_members, simple = true)
	testing.expect_value(t, invalid, Error.Invalid_Kind)
	array, _ := artifact_array(artifact, floating, 2)
	good_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "array", good_members, .Variable, array, false, {})
	_, _ = artifact_symbol(artifact, "nested", good_members, .Variable, simple, false, {})
	pointer, _ := artifact_pointer(artifact, text)
	_, _ = artifact_symbol(artifact, "pointer", good_members, .Variable, pointer, false, {})
	_, nested_error := retained_struct_type(artifact, good_members, simple = true)
	testing.expect_value(t, nested_error, Error.None)
	strings, _ := artifact_array(artifact, text, 2)
	bad_array_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "strings", bad_array_members, .Variable, strings, false, {})
	_, array_error := retained_struct_type(artifact, bad_array_members, simple = true)
	testing.expect_value(t, array_error, Error.Invalid_Kind)
	enum_members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, enum_members, integer, target.windows_amd64())
	enum_field, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "value", enum_field, .Variable, enum_type, false, {})
	_, incomplete := retained_struct_type(artifact, enum_field, simple = true)
	testing.expect_value(t, incomplete, Error.Invalid_Kind)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	_, complete := retained_struct_type(artifact, enum_field, simple = true)
	testing.expect_value(t, complete, Error.None)
}

@(test)
retained_struct_custom_alignment_controls_identity_and_layout :: proc(t: ^testing.T) {
	for target_alignment in ([?]u16{2, 4}) {
		description := target.windows_amd64()
		description.layout.basic.integer_32.align = target_alignment
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		members, _ := artifact_scope(artifact, 0, .Block)
		u32_type, _ := retained_typed_basic(artifact, .U32)
		u8_type, _ := retained_typed_basic(artifact, .U8)
		_, _ = artifact_symbol(artifact, "a", members, .Variable, u32_type, false, {})
		field, _ := artifact_symbol(artifact, "b", members, .Variable, u8_type, false, {})
		plain, _ := retained_struct_type(artifact, members)
		natural, natural_error := retained_struct_type(artifact, members, alignment = u64(target_alignment), description = description)
		if !testing.expect_value(t, natural_error, Error.None) {return}
		aligned_one, one_error := retained_struct_type(artifact, members, alignment = 1, description = description)
		if !testing.expect_value(t, one_error, Error.None) {return}
		aligned_eight, eight_error := retained_struct_type(artifact, members, alignment = 8, description = description)
		if !testing.expect_value(t, eight_error, Error.None) {return}
		raw, raw_error := retained_struct_type(artifact, members, raw_union = true, alignment = 2, description = description)
		if !testing.expect_value(t, raw_error, Error.None) {return}
		equal, equal_error := types_equal(artifact, plain, natural)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, equal)
		equal, equal_error = types_equal(artifact, plain, aligned_one)
		testing.expect_value(t, equal_error, Error.None)
		testing.expect(t, !equal)
		size, alignment, extent_error := type_extent(artifact, aligned_one, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(5))
		testing.expect_value(t, alignment, u64(1))
		size, alignment, extent_error = type_extent(artifact, aligned_eight, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(8))
		testing.expect_value(t, alignment, u64(8))
		array, _ := artifact_array(artifact, aligned_eight, 2)
		size, alignment, extent_error = type_extent(artifact, array, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(16))
		testing.expect_value(t, alignment, u64(8))
		offset, offset_error := field_offset(artifact, aligned_one, field, description)
		testing.expect_value(t, offset_error, Error.None)
		testing.expect_value(t, offset, u64(4))
		size, alignment, extent_error = type_extent(artifact, raw, description)
		testing.expect_value(t, extent_error, Error.None)
		testing.expect_value(t, size, u64(4))
		testing.expect_value(t, alignment, u64(2))
		alternate := description
		alternate.layout.basic.integer_32.align = 1
		_, _, extent_error = type_extent(artifact, aligned_one, alternate)
		testing.expect_value(t, extent_error, Error.Invalid_Kind)
		_, offset_error = field_offset(artifact, aligned_one, field, alternate)
		testing.expect_value(t, offset_error, Error.Invalid_Kind)
		_, mixed_error := retained_struct_type(artifact, members, alignment = 4, description = alternate)
		testing.expect_value(t, mixed_error, Error.Invalid_Kind)
		_, packed_error := retained_struct_type(artifact, members, packed = true, alignment = 4, description = description)
		testing.expect_value(t, packed_error, Error.Invalid_Value)
		_, invalid_error := retained_struct_type(artifact, members, alignment = 3, description = description)
		testing.expect_value(t, invalid_error, Error.Invalid_Value)
	}
}

@(test)
retained_struct_alignment_requires_integer_power_of_two :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	data := (^Retained_Checker_Data)(checker)
	integer, _ := retained_untyped_basic(artifact, .Integer)
	typed_integer, _ := retained_typed_basic(artifact, .U32)
	typed_float, _ := retained_typed_basic(artifact, .F32)
	enum_base, _ := artifact_integer(artifact, false, 32)
	enum_scope, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := artifact_enum(artifact, enum_scope, enum_base)
	named_enum, _ := artifact_distinct(artifact, enum_type)
	input := Retained_Check_Input{checker = checker, description = target.windows_amd64(), scratch = context.allocator}
	for item in ([?]struct {value: Exact_Value, type: Type_ID, covered: bool, alignment: u64}{
		{exact_test_int("1"), integer, true, 1},
		{exact_test_int("16"), typed_integer, true, 16},
		{exact_test_int("0"), integer, false, 0},
		{exact_test_int("-2"), integer, false, 0},
		{exact_test_int("3"), integer, false, 0},
		{exact_test_int("9223372036854775808"), integer, false, 0},
		{exact_test_int("4"), typed_float, false, 0},
		{exact_test_int("4"), enum_type, false, 0},
		{exact_test_int("4"), named_enum, false, 0},
		{{kind = .Rational, components = {{kind = .Rational, text = "4/1"}, {}, {}, {}}}, integer, false, 0},
	}) {
		exact, store_error := retained_store_exact(data, 0, item.value)
		if !testing.expect_value(t, store_error, Error.None) {return}
		value, covered, error := retained_struct_alignment(input, {mode = .Constant, type = item.type, exact = exact})
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, covered, item.covered)
		if covered {testing.expect_value(t, value, item.alignment)}
	}
}

@(test)
retained_type_resolves_custom_struct_alignment :: proc(t: ^testing.T) {
	text := "struct #align(4) {a:u32}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Hash, span = {1, 7, 8}, origin = 1},
		{kind = .Identifier, span = {1, 8, 13}, origin = 2},
		{kind = .Open_Paren, span = {1, 13, 14}, origin = 3},
		{kind = .Integer, span = {1, 14, 15}, origin = 4},
		{kind = .Close_Paren, span = {1, 15, 16}, origin = 5},
		{kind = .Open_Brace, span = {1, 17, 18}, origin = 6},
		{kind = .Identifier, span = {1, 18, 19}, origin = 7},
		{kind = .Colon, span = {1, 19, 20}, origin = 8},
		{kind = .Identifier, span = {1, 20, 23}, origin = 9},
		{kind = .Close_Brace, span = {1, 23, 24}, origin = 10},
		{kind = .EOF, span = {1, 24, 24}, origin = 11},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 24}, tokens = {0, 12}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 24}, tokens = {0, 11}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Aggregate_Tag_List, parent = 2, span = {1, 7, 16}, tokens = {1, 6}},
		{kind = .Aggregate_Tag, parent = 4, span = {1, 7, 16}, tokens = {1, 6}},
		{kind = .Operator, parent = 5, span = {1, 7, 8}, tokens = {1, 2}},
		{kind = .Name, parent = 5, span = {1, 8, 13}, tokens = {2, 3}},
		{kind = .Parenthesized_Expression, parent = 5, span = {1, 13, 16}, tokens = {3, 6}},
		{kind = .Literal_Expression, parent = 8, span = {1, 14, 15}, tokens = {4, 5}},
		{kind = .Field_List, parent = 2, span = {1, 17, 24}, tokens = {6, 11}},
		{kind = .Field_Declaration, parent = 10, span = {1, 18, 23}, tokens = {7, 10}},
		{kind = .Name_List, parent = 11, span = {1, 18, 19}, tokens = {7, 8}},
		{kind = .Name, parent = 12, span = {1, 18, 19}, tokens = {7, 8}},
		{kind = .Operator, parent = 11, span = {1, 19, 20}, tokens = {8, 9}},
		{kind = .Identifier_Expression, parent = 11, span = {1, 20, 23}, tokens = {9, 10}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope, _ := artifact_scope(artifact, 0, .File)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	_, _ = artifact_symbol(artifact, "u32", scope, .Type_Name, u32_type, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	digits := [?]u8{4}
	number := literal.Number{kind = .Integer, base = 10, digits = digits[:]}
	description := target.windows_amd64()
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
		description = description, scratch = context.allocator,
		number_reader = {user_data = &number, decode = retained_literal_test_operand_number},
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	size, alignment, extent_error := type_extent(artifact, resolved, description)
	testing.expect_value(t, extent_error, Error.None)
	testing.expect_value(t, size, u64(4))
	testing.expect_value(t, alignment, u64(4))
	testing.expect_value(t, report.node_total, u64(0))
	bad_snapshot, bad_snapshot_error := source.create_snapshot(1, "input.odin", "struct #align(3) {x:u32}", context.allocator)
	if !testing.expect_value(t, bad_snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&bad_snapshot)
	bad_tree, bad_tree_error := syntax.create_tree(bad_snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, bad_tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&bad_tree)
	digits[0] = 3
	input.tree, input.snapshot = bad_tree, bad_snapshot
	_, missing_sink := retained_resolve_type(input, &report)
	testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
	messages: [2]diagnostic.Message
	storage: [128]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:]}
	input.diagnostics = &sink
	recovered, error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, error, Error.None) {return}
	path: [65]Type_ID
	testing.expect(t, !retained_type_proven((^Artifact_Data)(artifact), recovered, &path, 0))
	if testing.expect_value(t, sink.message_count, 1) {
		testing.expect_value(t, messages[0].primary, source.Span{1, 13, 16})
		testing.expect_value(t, messages[0].message, "#align must be a power of 2, got 3")
	}
}

@(test)
retained_struct_alignment_target_survives_artifact_fork :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	members, _ := artifact_scope(artifact, 0, .Block)
	field_type, _ := retained_typed_basic(artifact, .U32)
	_, _ = artifact_symbol(artifact, "x", members, .Variable, field_type, false, {})
	description := target.windows_amd64()
	aligned, align_error := retained_struct_type(artifact, members, alignment = 4, description = description)
	if !testing.expect_value(t, align_error, Error.None) {return}
	fork, fork_error := fork_artifact(artifact, context.allocator)
	if !testing.expect_value(t, fork_error, Error.None) {return}
	defer destroy_artifact(&fork)
	_, _, extent_error := type_extent(fork, aligned, description)
	testing.expect_value(t, extent_error, Error.None)
	alternate := description
	alternate.layout.basic.integer_32.align = 2
	_, _, alternate_error := type_extent(fork, aligned, alternate)
	testing.expect_value(t, alternate_error, Error.Invalid_Kind)
	_, mixed_error := retained_struct_type(fork, members, alignment = 2, description = alternate)
	testing.expect_value(t, mixed_error, Error.Invalid_Kind)
}
