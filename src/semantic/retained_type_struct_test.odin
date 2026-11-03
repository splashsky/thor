package semantic

import "../source"
import "../syntax"
import "../target"
import "core:testing"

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
