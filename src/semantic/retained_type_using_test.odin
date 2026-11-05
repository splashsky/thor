package semantic

import "../target"
import "../source"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(test)
retained_subtype_field_does_not_promote_members :: proc(t: ^testing.T) {
	text := "struct {#subtype base:T}"
	snapshot, _ := source.create_snapshot(1, "input.odin", text, context.allocator)
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Open_Brace, span = {1, 7, 8}, origin = 1},
		{kind = .Hash, span = {1, 8, 9}, origin = 2},
		{kind = .Identifier, span = {1, 9, 16}, origin = 3},
		{kind = .Identifier, span = {1, 17, 21}, origin = 4},
		{kind = .Colon, span = {1, 21, 22}, origin = 5},
		{kind = .Identifier, span = {1, 22, 23}, origin = 6},
		{kind = .Close_Brace, span = {1, 23, 24}, origin = 7},
		{kind = .EOF, span = {1, 24, 24}, origin = 8},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 24}, tokens = {0, 9}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 24}, tokens = {0, 8}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 7, 24}, tokens = {1, 8}},
		{kind = .Field_Declaration, parent = 4, span = {1, 8, 23}, tokens = {2, 7}},
		{kind = .Parameter_Prefix_List, parent = 5, span = {1, 8, 16}, tokens = {2, 4}},
		{kind = .Parameter_Prefix, parent = 6, span = {1, 8, 16}, tokens = {2, 4}},
		{kind = .Operator, parent = 7, span = {1, 8, 9}, tokens = {2, 3}},
		{kind = .Name, parent = 7, span = {1, 9, 16}, tokens = {3, 4}},
		{kind = .Name_List, parent = 5, span = {1, 17, 21}, tokens = {4, 5}},
		{kind = .Name, parent = 10, span = {1, 17, 21}, tokens = {4, 5}},
		{kind = .Operator, parent = 5, span = {1, 21, 22}, tokens = {5, 6}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 22, 23}, tokens = {6, 7}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	for invalid in ([?]bool{false, true}) {
		artifact, _ := create_artifact(context.allocator)
		file, _ := artifact_scope(artifact, 0, .File)
		inner_scope, _ := artifact_scope(artifact, 0, .Block)
		integer, _ := retained_typed_basic(artifact, .Int)
		_, _ = artifact_symbol(artifact, "value", inner_scope, .Variable, integer, false, {})
		inner, _ := retained_struct_type(artifact, inner_scope)
		field_type := integer if invalid else inner
		_, _ = artifact_symbol(artifact, "T", file, .Type_Name, field_type, false, {})
		checker, _ := create_retained_checker(artifact, context.allocator)
		messages: [2]diagnostic.Message
		text_buffer: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text_buffer[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
		}
		report: Uncovered_Report
		resolved, error := retained_resolve_type(input, &report)
		if testing.expect_value(t, error, Error.None) {
			if invalid {
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].primary, source.Span{1, 17, 21})
					testing.expect_value(t, messages[0].message, "'subtype' cannot be applied to the field 'base' of type 'int'")
				}
			} else {
				testing.expect_value(t, sink.message_count, 0)
				_, lookup_error := retained_lookup_field(artifact, resolved, "value", input.description, context.allocator)
				testing.expect_value(t, lookup_error, Error.Unresolved)
				outer_pointer, _ := artifact_pointer(artifact, resolved)
				inner_pointer, _ := artifact_pointer(artifact, inner)
				ordinary_scope, _ := artifact_scope(artifact, 0, .Block)
				_, _ = artifact_symbol(artifact, "base", ordinary_scope, .Variable, inner, false, {})
				ordinary, _ := retained_struct_type(artifact, ordinary_scope)
				equal, equal_error := types_equal(artifact, resolved, ordinary)
				testing.expect_value(t, equal_error, Error.None)
				testing.expect(t, !equal)
				using_scope, _ := artifact_scope(artifact, 0, .Block)
				using_symbol, _ := artifact_symbol(artifact, "base", using_scope, .Variable, inner, false, {})
				testing.expect_value(t, retained_struct_add_using(artifact, using_scope, using_symbol, {}), Error.None)
				using_type, _ := retained_struct_type(artifact, using_scope)
				equal, equal_error = types_equal(artifact, resolved, using_type)
				testing.expect_value(t, equal_error, Error.None)
				testing.expect(t, !equal)
				path, found, path_error := retained_record_pointer_subtype(artifact, outer_pointer, inner_pointer, input.description)
				testing.expect_value(t, path_error, Error.None)
				testing.expect(t, found)
				info, info_error := retained_pointer_subtype_info(artifact, path, input.description)
				testing.expect_value(t, info_error, Error.None)
				testing.expect_value(t, info.offset, u64(0))
				fork, fork_error := fork_artifact(artifact, context.allocator)
				if testing.expect_value(t, fork_error, Error.None) {
					_, fork_found, fork_path_error := retained_record_pointer_subtype(fork, outer_pointer, inner_pointer, input.description)
					testing.expect_value(t, fork_path_error, Error.None)
					testing.expect(t, fork_found)
					destroy_artifact(&fork)
				}
			}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
	}
}

@(test)
retained_using_fields_resolve_paths_and_offsets :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	inner_scope, _ := artifact_scope(artifact, 0, .Block)
	x, _ := artifact_symbol(artifact, "x", inner_scope, .Variable, u32_type, false, {})
	y, _ := artifact_symbol(artifact, "y", inner_scope, .Variable, u16_type, false, {})
	inner, _ := retained_struct_type(artifact, inner_scope)
	named_inner, _ := artifact_distinct(artifact, inner)
	middle_scope, _ := artifact_scope(artifact, 0, .Block)
	carrier, _ := artifact_symbol(artifact, "i", middle_scope, .Variable, named_inner, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, middle_scope, carrier, {}), Error.None)
	_, _ = artifact_symbol(artifact, "m", middle_scope, .Variable, u8_type, false, {})
	testing.expect_value(t, retained_struct_using_names(artifact, middle_scope, context.allocator), Error.None)
	middle, _ := retained_struct_type(artifact, middle_scope)
	outer_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "h", outer_scope, .Variable, u8_type, false, {})
	outer_carrier, _ := artifact_symbol(artifact, "nested", outer_scope, .Variable, middle, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, outer_scope, outer_carrier, {}), Error.None)
	testing.expect_value(t, retained_struct_using_names(artifact, outer_scope, context.allocator), Error.None)
	outer, _ := retained_struct_type(artifact, outer_scope)
	for item in ([?]struct {name: string, field: Symbol_ID, offset: u64}{
		{"x", x, 4}, {"y", y, 8},
	}) {
		selected, error := retained_lookup_field(artifact, outer, item.name, description, context.allocator)
		if !testing.expect_value(t, error, Error.None) {return}
		defer delete(selected.path, context.allocator)
		testing.expect_value(t, selected.field, item.field)
		testing.expect_value(t, selected.offset, item.offset)
		testing.expect(t, !selected.indirect)
		if testing.expect_value(t, len(selected.path), 3) {
			testing.expect_value(t, selected.path[0].symbol, outer_carrier)
			testing.expect_value(t, selected.path[1].symbol, carrier)
			testing.expect_value(t, selected.path[2].symbol, item.field)
			testing.expect_value(t, selected.path[2].array_index, -1)
		}
	}
	selected, missing_error := retained_lookup_field(artifact, outer, "missing", description, context.allocator)
	testing.expect_value(t, missing_error, Error.Unresolved)
	testing.expect(t, selected.path == nil)
	_, blank_error := retained_lookup_field(artifact, outer, "_", description, context.allocator)
	testing.expect_value(t, blank_error, Error.Unresolved)
	_, allocator_error := retained_lookup_field(artifact, outer, "x", description, {})
	testing.expect_value(t, allocator_error, Error.Invalid_Allocator)
	pointer, _ := artifact_pointer(artifact, named_inner)
	ptr_scope, _ := artifact_scope(artifact, 0, .Block)
	ptr_carrier, _ := artifact_symbol(artifact, "p", ptr_scope, .Variable, pointer, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, ptr_scope, ptr_carrier, {}), Error.None)
	ptr_outer, _ := retained_struct_type(artifact, ptr_scope)
	pointed, ptr_error := retained_lookup_field(artifact, ptr_outer, "x", description, context.allocator)
	if testing.expect_value(t, ptr_error, Error.None) {
		defer delete(pointed.path, context.allocator)
		testing.expect_value(t, pointed.field, x)
		testing.expect_value(t, pointed.offset, u64(0))
		testing.expect(t, pointed.indirect)
	}
	pointer_to_outer, _ := artifact_pointer(artifact, outer)
	pointed, ptr_error = retained_lookup_field(artifact, pointer_to_outer, "y", description, context.allocator)
	if testing.expect_value(t, ptr_error, Error.None) {
		defer delete(pointed.path, context.allocator)
		testing.expect_value(t, pointed.field, y)
		testing.expect(t, pointed.indirect)
	}
}

@(test)
retained_using_array_aliases_and_collisions :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	array, _ := artifact_array(artifact, u16_type, 4)
	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "h", scope, .Variable, u8_type, false, {})
	carrier, _ := artifact_symbol(artifact, "v", scope, .Variable, array, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, scope, carrier, {}), Error.None)
	testing.expect_value(t, retained_struct_using_names(artifact, scope, context.allocator), Error.None)
	outer, _ := retained_struct_type(artifact, scope)
	for item in ([?]struct {name: string, index: int, offset: u64}{
		{"x", 0, 2}, {"g", 1, 4}, {"z", 2, 6}, {"a", 3, 8},
	}) {
		selected, error := retained_lookup_field(artifact, outer, item.name, description, context.allocator)
		if !testing.expect_value(t, error, Error.None) {return}
		defer delete(selected.path, context.allocator)
		testing.expect_value(t, selected.offset, item.offset)
		testing.expect(t, !selected.indirect)
		field_type, type_error := symbol_type(artifact, selected.field)
		testing.expect_value(t, type_error, Error.None)
		testing.expect_value(t, field_type, u16_type)
		if testing.expect_value(t, len(selected.path), 2) {
			testing.expect_value(t, selected.path[0].symbol, carrier)
			testing.expect_value(t, selected.path[1].symbol, selected.field)
			testing.expect_value(t, selected.path[1].array_index, item.index)
		}
	}
	collision, _ := artifact_scope(artifact, 0, .Block)
	duplicate, _ := artifact_symbol(artifact, "a", collision, .Variable, array, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, collision, duplicate, {}), Error.None)
	testing.expect_value(t, retained_struct_using_names(artifact, collision, context.allocator), Error.Invalid_Kind)
	oversized, _ := artifact_array(artifact, u16_type, 5)
	bad_scope, _ := artifact_scope(artifact, 0, .Block)
	bad_carrier, _ := artifact_symbol(artifact, "v", bad_scope, .Variable, oversized, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, bad_scope, bad_carrier, {}), Error.Invalid_Kind)
}

@(test)
retained_using_bit_field_selection_preserves_offsets :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	u8_type, _ := retained_typed_basic(artifact, .U8)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	fields := [?]Retained_Bit_Field{{"a", u8_type, 3, {}}, {"b", u8_type, 5, {}}}
	bits, bit_error := retained_bit_field_type(artifact, u16_type, fields[:], description)
	if !testing.expect_value(t, bit_error, Error.None) {return}
	named, _ := artifact_distinct(artifact, bits)
	direct, direct_error := retained_lookup_field(artifact, named, "b", description, context.allocator)
	if !testing.expect_value(t, direct_error, Error.None) {return}
	defer delete(direct.path, context.allocator)
	testing.expect_value(t, direct.offset, u64(0))
	testing.expect_value(t, direct.bit_offset, u64(3))
	testing.expect_value(t, direct.bit_width, u8(5))
	testing.expect(t, !direct.indirect)
	testing.expect_value(t, len(direct.path), 1)

	scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "h", scope, .Variable, u8_type, false, {})
	carrier, _ := artifact_symbol(artifact, "bits", scope, .Variable, named, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, scope, carrier, {}), Error.None)
	testing.expect_value(t, retained_struct_using_names(artifact, scope, context.allocator), Error.None)
	outer, _ := retained_struct_type(artifact, scope)
	selected, selection_error := retained_lookup_field(artifact, outer, "b", description, context.allocator)
	if !testing.expect_value(t, selection_error, Error.None) {return}
	defer delete(selected.path, context.allocator)
	testing.expect_value(t, selected.field, direct.field)
	testing.expect_value(t, selected.offset, u64(2))
	testing.expect_value(t, selected.bit_offset, u64(3))
	testing.expect_value(t, selected.bit_width, u8(5))
	testing.expect(t, !selected.indirect)
	if testing.expect_value(t, len(selected.path), 2) {
		testing.expect_value(t, selected.path[0].symbol, carrier)
		testing.expect_value(t, selected.path[1].symbol, direct.field)
	}

	pointer, _ := artifact_pointer(artifact, named)
	ptr_scope, _ := artifact_scope(artifact, 0, .Block)
	ptr_carrier, _ := artifact_symbol(artifact, "bits", ptr_scope, .Variable, pointer, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, ptr_scope, ptr_carrier, {}), Error.None)
	ptr_outer, _ := retained_struct_type(artifact, ptr_scope)
	pointed, ptr_error := retained_lookup_field(artifact, ptr_outer, "b", description, context.allocator)
	if !testing.expect_value(t, ptr_error, Error.None) {return}
	defer delete(pointed.path, context.allocator)
	testing.expect(t, pointed.indirect)
	testing.expect_value(t, pointed.offset, u64(0))
	testing.expect_value(t, pointed.bit_offset, u64(3))
	testing.expect_value(t, pointed.bit_width, u8(5))

	_, _ = artifact_symbol(artifact, "b", scope, .Variable, u8_type, false, {})
	testing.expect_value(t, retained_struct_using_names(artifact, scope, context.allocator), Error.Invalid_Kind)
}

@(test)
retained_using_fields_change_struct_identity :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	field_type, _ := retained_typed_basic(artifact, .U8)
	inner_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", inner_scope, .Variable, field_type, false, {})
	inner, _ := retained_struct_type(artifact, inner_scope)
	plain_scope, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "v", plain_scope, .Variable, inner, false, {})
	plain, _ := retained_struct_type(artifact, plain_scope)
	using_scope, _ := artifact_scope(artifact, 0, .Block)
	carrier, _ := artifact_symbol(artifact, "v", using_scope, .Variable, inner, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, using_scope, carrier, {}), Error.None)
	using_type, _ := retained_struct_type(artifact, using_scope)
	equal, equal_error := types_equal(artifact, plain, using_type)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, !equal)
	twin_scope, _ := artifact_scope(artifact, 0, .Block)
	twin_carrier, _ := artifact_symbol(artifact, "v", twin_scope, .Variable, inner, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, twin_scope, twin_carrier, {}), Error.None)
	twin, _ := retained_struct_type(artifact, twin_scope)
	equal, equal_error = types_equal(artifact, using_type, twin)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	collision, _ := artifact_symbol(artifact, "x", using_scope, .Variable, field_type, false, {})
	_ = collision
	testing.expect_value(t, retained_struct_using_names(artifact, using_scope, context.allocator), Error.Invalid_Kind)
	two_scope, _ := artifact_scope(artifact, 0, .Block)
	first, _ := artifact_symbol(artifact, "a", two_scope, .Variable, inner, false, {})
	second, _ := artifact_symbol(artifact, "b", two_scope, .Variable, inner, false, {})
	testing.expect_value(t, retained_struct_add_using(artifact, two_scope, first, {}), Error.None)
	testing.expect_value(t, retained_struct_add_using(artifact, two_scope, second, {}), Error.None)
	testing.expect_value(t, retained_struct_using_names(artifact, two_scope, context.allocator), Error.Invalid_Kind)
}

@(test)
retained_using_lookup_has_no_fixed_depth_limit :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	scope, _ := artifact_scope(artifact, 0, .Block)
	leaf, _ := artifact_symbol(artifact, "value", scope, .Variable, u8_type, false, {})
	current, _ := retained_struct_type(artifact, scope)
	for i in 0..<40 {
		scope, _ = artifact_scope(artifact, 0, .Block)
		buffer: [24]u8
		buffer[0] = 'c'
		digits := render_u64(u64(i), buffer[1:])
		name := string(buffer[:1 + len(digits)])
		carrier, _ := artifact_symbol(artifact, name, scope, .Variable, current, false, {})
		if !testing.expect_value(t, retained_struct_add_using(artifact, scope, carrier, {}), Error.None) {return}
		current, _ = retained_struct_type(artifact, scope)
	}
	testing.expect_value(t, retained_struct_using_names(artifact, scope, context.allocator), Error.None)
	selected, lookup_error := retained_lookup_field(artifact, current, "value", target.windows_amd64(), context.allocator)
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	defer delete(selected.path, context.allocator)
	testing.expect_value(t, selected.field, leaf)
	testing.expect_value(t, len(selected.path), 41)
	testing.expect_value(t, selected.offset, u64(0))
}

@(test)
retained_type_resolves_named_using_fields :: proc(t: ^testing.T) {
	for example in ([?]struct {spelling, text: string, array, bits: bool}{
		{"v", "struct {using v:T}", false, false}, {"_", "struct {using _:T}", false, false},
		{"x", "struct {using x:T}", false, false}, {"v", "struct {using v:T}", true, false},
		{"v", "struct {using v:T}", false, true},
	}) {
		spelling, text := example.spelling, example.text
		snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
			{kind = .Open_Brace, span = {1, 7, 8}, origin = 1},
			{kind = .Kw_Using, span = {1, 8, 13}, origin = 2},
			{kind = .Identifier, span = {1, 14, 15}, origin = 3},
			{kind = .Colon, span = {1, 15, 16}, origin = 4},
			{kind = .Identifier, span = {1, 16, 17}, origin = 5},
			{kind = .Close_Brace, span = {1, 17, 18}, origin = 6},
			{kind = .EOF, span = {1, 18, 18}, origin = 7},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, 18}, tokens = {0, 8}},
			{kind = .Struct_Type, parent = 1, span = {1, 0, 18}, tokens = {0, 7}},
			{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
			{kind = .Field_List, parent = 2, span = {1, 7, 18}, tokens = {1, 7}},
			{kind = .Field_Declaration, parent = 4, span = {1, 8, 17}, tokens = {2, 6}},
			{kind = .Operator, parent = 5, span = {1, 8, 13}, tokens = {2, 3}},
			{kind = .Name_List, parent = 5, span = {1, 14, 15}, tokens = {3, 4}},
			{kind = .Name, parent = 7, span = {1, 14, 15}, tokens = {3, 4}},
			{kind = .Operator, parent = 5, span = {1, 15, 16}, tokens = {4, 5}},
			{kind = .Identifier_Expression, parent = 5, span = {1, 16, 17}, tokens = {5, 6}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		file_scope, _ := artifact_scope(artifact, 0, .File)
		inner_scope, _ := artifact_scope(artifact, 0, .Block)
		u32_type, _ := retained_typed_basic(artifact, .U32)
		x, _ := artifact_symbol(artifact, "x", inner_scope, .Variable, u32_type, false, {})
		inner, _ := retained_struct_type(artifact, inner_scope)
		if example.array {inner, _ = artifact_array(artifact, u32_type, 2)}
		if example.bits {
			fields := [?]Retained_Bit_Field{{"x", u32_type, 3, {}}}
			inner, _ = retained_bit_field_type(artifact, u32_type, fields[:], target.windows_amd64())
		}
		_, _ = artifact_symbol(artifact, "T", file_scope, .Type_Name, inner, false, {})
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = file_scope, node = 2, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator,
		}
		report: Uncovered_Report
		resolved, resolve_error := retained_resolve_type(input, &report)
		if spelling == "x" {
			testing.expect_value(t, resolve_error, Error.Uncovered_Construct)
			testing.expect_value(t, report.node_total, u64(1))
			continue
		}
		if !testing.expect_value(t, resolve_error, Error.None) {return}
		selected, lookup_error := retained_lookup_field(artifact, resolved, "x", input.description, context.allocator)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		defer delete(selected.path, context.allocator)
		if example.bits {
			testing.expect_value(t, selected.bit_offset, u64(0))
			testing.expect_value(t, selected.bit_width, u8(3))
		} else if example.array {
			field_type, type_error := symbol_type(artifact, selected.field)
			testing.expect_value(t, type_error, Error.None)
			testing.expect_value(t, field_type, u32_type)
			if testing.expect_value(t, len(selected.path), 2) {
				testing.expect_value(t, selected.path[1].array_index, 0)
			}
		} else {
			testing.expect_value(t, selected.field, x)
		}
		testing.expect_value(t, len(selected.path), 2)
		testing.expect_value(t, report.node_total, u64(0))
	}
}

@(test)
retained_type_resolves_unnamed_using_fields :: proc(t: ^testing.T) {
	text := "struct {using T}"
	snapshot, source_error := source.create_snapshot(1, "input.odin", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	tokens := [?]syntax.Token{
		{kind = .Kw_Struct, span = {1, 0, 6}, origin = 0},
		{kind = .Open_Brace, span = {1, 7, 8}, origin = 1},
		{kind = .Kw_Using, span = {1, 8, 13}, origin = 2},
		{kind = .Identifier, span = {1, 14, 15}, origin = 3},
		{kind = .Close_Brace, span = {1, 15, 16}, origin = 4},
		{kind = .EOF, span = {1, 16, 16}, origin = 5},
	}
	nodes := [?]syntax.Node{
		{kind = .File, span = {1, 0, 16}, tokens = {0, 6}},
		{kind = .Struct_Type, parent = 1, span = {1, 0, 16}, tokens = {0, 5}},
		{kind = .Operator, parent = 2, span = {1, 0, 6}, tokens = {0, 1}},
		{kind = .Field_List, parent = 2, span = {1, 7, 16}, tokens = {1, 5}},
		{kind = .Field_Declaration, parent = 4, span = {1, 8, 15}, tokens = {2, 4}},
		{kind = .Operator, parent = 5, span = {1, 8, 13}, tokens = {2, 3}},
		{kind = .Identifier_Expression, parent = 5, span = {1, 14, 15}, tokens = {3, 4}},
	}
	tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
	if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
	defer syntax.destroy_tree(&tree)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	file_scope, _ := artifact_scope(artifact, 0, .File)
	inner_scope, _ := artifact_scope(artifact, 0, .Block)
	u32_type, _ := retained_typed_basic(artifact, .U32)
	x, _ := artifact_symbol(artifact, "x", inner_scope, .Variable, u32_type, false, {})
	inner, _ := retained_struct_type(artifact, inner_scope)
	_, _ = artifact_symbol(artifact, "T", file_scope, .Type_Name, inner, false, {})
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	input := Retained_Check_Input{
		checker = checker, tree = tree, scope = file_scope, node = 2, snapshot = snapshot,
		description = target.windows_amd64(), scratch = context.allocator,
	}
	report: Uncovered_Report
	resolved, resolve_error := retained_resolve_type(input, &report)
	if !testing.expect_value(t, resolve_error, Error.None) {return}
	selected, lookup_error := retained_lookup_field(artifact, resolved, "x", input.description, context.allocator)
	if !testing.expect_value(t, lookup_error, Error.None) {return}
	defer delete(selected.path, context.allocator)
	testing.expect_value(t, selected.field, x)
	testing.expect_value(t, len(selected.path), 2)
	blank_name, blank_error := symbol_name(artifact, selected.path[0].symbol)
	testing.expect_value(t, blank_error, Error.None)
	testing.expect_value(t, blank_name, "_")
}
