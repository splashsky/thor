package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"
import "core:testing"

@(private="package")
select_case :: struct {
	messages: [8]diagnostic.Message,
	labels:   [8]diagnostic.Label,
	text:     [2048]u8,
}

@(private="package")
select_description :: proc() -> target.Description {
	return target.Description{pointer_bits = 64, byte_order = .Little}
}

@(private="package")
select_struct_fixture :: proc(t: ^testing.T, artifact: Artifact) -> (Type_ID, Scope_ID, Type_ID) {
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	node, _ := artifact_struct(artifact, fields)
	f32, _ := artifact_float(artifact, 32)
	x, _ := artifact_symbol(artifact, "x", fields, .Variable, f32, false, {})
	y, _ := artifact_symbol(artifact, "y", fields, .Variable, f32, false, {})
	if fields == 0 || node == 0 || f32 == 0 || x == 0 || y == 0 {
		return 0, 0, 0
	}
	return node, fields, f32
}

@(test)
selects_struct_fields :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node, _, f32 := select_struct_fixture(t, artifact)
	if node == 0 || f32 == 0 {
		return
	}
	diagnostics: select_case
	found, _, found_error := check_select(artifact, Operand{type = node}, "x", false, {}, {}, "s", "S", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found.type, f32)
	testing.expect_value(t, found.constant, Constant_ID(0))
	missing_diagnostics: select_case
	_, missing_found, missing_error := check_select(artifact, Operand{type = node}, "z", false, {}, {}, "s", "S", select_description(), scratch, missing_diagnostics.messages[:], missing_diagnostics.labels[:], missing_diagnostics.text[:])
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_found, 1)
	testing.expect_value(t, missing_diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, missing_diagnostics.messages[0].message, "'s' of type 'S' has no field 'z'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
selects_suggest_close_direct_fields :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node, _, _ := select_struct_fixture(t, artifact)
	if node == 0 {
		return
	}
	// A close miss on a direct struct suggests every near field
	// while the domain renders the anonymous shape structurally.
	near_diagnostics: select_case
	_, near_found, near_error := check_select(artifact, Operand{type = node}, "xx", false, {}, {}, "s", "struct {x: f32, y: f32}", select_description(), scratch, near_diagnostics.messages[:], near_diagnostics.labels[:], near_diagnostics.text[:])
	testing.expect_value(t, near_error, Error.None)
	testing.expect_value(t, near_found, 1)
	testing.expect_value(t, near_diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, near_diagnostics.messages[0].message, "'s' of type 'struct {x: f32, y: f32}' has no field 'xx'")
	testing.expect_value(t, len(near_diagnostics.messages[0].notes), 3)
	testing.expect_value(t, near_diagnostics.messages[0].notes[0], "\tSuggestion: Did you mean?")
	testing.expect_value(t, near_diagnostics.messages[0].notes[1], "\t\tx")
	testing.expect_value(t, near_diagnostics.messages[0].notes[2], "\t\ty")
	// Pointer bases stay head-only even for close misses.
	pointed, _ := artifact_pointer(artifact, node)
	far_diagnostics: select_case
	_, far_found, far_error := check_select(artifact, Operand{type = pointed}, "xx", false, {}, {}, "p", "^struct {x: f32, y: f32}", select_description(), scratch, far_diagnostics.messages[:], far_diagnostics.labels[:], far_diagnostics.text[:])
	testing.expect_value(t, far_error, Error.None)
	testing.expect_value(t, far_found, 1)
	testing.expect_value(t, far_diagnostics.messages[0].message, "'p' of type '^struct {x: f32, y: f32}' has no field 'xx'")
	testing.expect_value(t, len(far_diagnostics.messages[0].notes), 0)
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
selects_procedure_declared_by :: proc(t: ^testing.T) {	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	params, _ := artifact_scope(artifact, root, .Block)
	results, _ := artifact_scope(artifact, root, .Block)
	routine, _ := artifact_proc(artifact, params, results, "odin")
	if root == 0 || params == 0 || results == 0 || routine == 0 {
		return
	}
	span := source.Span{1, 53, 56}
	diagnostics: select_case
	_, found, found_error := check_select(artifact, Operand{type = routine}, "S", false, span, span, "p", "proc", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, diagnostics.messages[0].message, "'S' is not declared by 'p'")
	testing.expect_value(t, diagnostics.messages[0].primary.start, u64(53))
	testing.expect_value(t, diagnostics.messages[0].primary.end, u64(56))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
selects_enum_members_through_types :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	fields := aggregate_member_scope(t, artifact)
	base, _ := artifact_integer(artifact, true, 0)
	enumeration, _ := artifact_enum(artifact, fields, base)
	five, _ := artifact_constant_integer(artifact, 0, "5")
	entries := [?]Enum_Entry{
		{name = "Red", span = {}},
		{name = "Green", value = five, has_value = true, span = {}},
	}
	if fields == 0 || base == 0 || enumeration == 0 || five == 0 {
		return
	}
	made: aggregate_case
	made_count, made_error := check_enum_values(artifact, enumeration, entries[:], test_description(), scratch, made.messages[:], made.labels[:], made.text[:])
	testing.expect_value(t, made_error, Error.None)
	testing.expect_value(t, made_count, 0)
	diagnostics: select_case
	found, found_count, found_error := check_select_type(artifact, enumeration, "C", "Green", {}, scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found_count, 0)
	testing.expect_value(t, found.type, enumeration)
	testing.expect(t, found.constant != Constant_ID(0), "member answers its constant")
	data, _ := artifact_data(artifact)
	if data == nil {
		testing.expect(t, false, "artifact data must be readable")
		return
	}
	constant := data.constants[int(found.constant) - 1]
	testing.expect_value(t, string(data.pool[constant.text_off:constant.text_off + constant.text_len]), "5")
	missing_diagnostics: select_case
	_, missing_found, missing_error := check_select_type(artifact, enumeration, "C", "Nope", {}, scratch, missing_diagnostics.messages[:], missing_diagnostics.labels[:], missing_diagnostics.text[:])
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_found, 1)
	testing.expect_value(t, missing_diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, missing_diagnostics.messages[0].message, "Type 'C' has no field 'Nope'")
	implicit_diagnostics: select_case
	implicit_scratch_buf: [8192]u8
	implicit_arena: mem.Arena
	mem.arena_init(&implicit_arena, implicit_scratch_buf[:])
	implicit_scratch := mem.arena_allocator(&implicit_arena)
	implicit, implicit_found, implicit_error := check_implicit_enum_selector(artifact, enumeration, "C", "Green", {}, implicit_scratch, implicit_diagnostics.messages[:], implicit_diagnostics.labels[:], implicit_diagnostics.text[:])
	testing.expect_value(t, implicit_error, Error.None)
	testing.expect_value(t, implicit_found, 0)
	testing.expect_value(t, implicit.type, enumeration)
	testing.expect(t, implicit.constant != 0)
	distinct_enum, distinct_error := artifact_distinct(artifact, enumeration)
	testing.expect_value(t, distinct_error, Error.None)
	distinct_value, distinct_found, distinct_select_error := check_implicit_enum_selector(artifact, distinct_enum, "D", "Green", {}, implicit_scratch, implicit_diagnostics.messages[:], implicit_diagnostics.labels[:], implicit_diagnostics.text[:])
	testing.expect_value(t, distinct_select_error, Error.None)
	testing.expect_value(t, distinct_found, 0)
	testing.expect_value(t, distinct_value.type, distinct_enum)
	testing.expect_value(t, distinct_value.constant, implicit.constant)
	_, invalid_found, invalid_error := check_implicit_enum_selector(artifact, base, "int", "Green", {}, implicit_scratch, implicit_diagnostics.messages[:], implicit_diagnostics.labels[:], implicit_diagnostics.text[:])
	testing.expect_value(t, invalid_found, 0)
	testing.expect_value(t, invalid_error, Error.Invalid_Type)
	miss: select_case
	_, miss_count, miss_error := check_implicit_enum_selector(artifact, enumeration, "C", "Gree", {}, implicit_scratch, miss.messages[:], miss.labels[:], miss.text[:])
	testing.expect_value(t, miss_error, Error.None)
	testing.expect_value(t, miss_count, 1)
	testing.expect_value(t, miss.messages[0].message, "Undeclared name 'Gree' for type 'C'")
	testing.expect_value(t, len(miss.messages[0].notes), 3)
	if len(miss.messages[0].notes) == 3 {
		testing.expect_value(t, miss.messages[0].notes[1], "\t\tGreen")
		testing.expect_value(t, miss.messages[0].notes[2], "\t\tRed")
	}
	node, _, _ := select_struct_fixture(t, artifact)
	if node == 0 {
		return
	}
	struct_diagnostics: select_case
	_, struct_found, struct_error := check_select_type(artifact, node, "S", "x", {}, scratch, struct_diagnostics.messages[:], struct_diagnostics.labels[:], struct_diagnostics.text[:])
	testing.expect_value(t, struct_error, Error.None)
	testing.expect_value(t, struct_found, 1)
	testing.expect_value(t, struct_diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, struct_diagnostics.messages[0].message, "Type 'S' has no field 'x'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
implicit_union_enum_member_counts_matching_variants :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	base, _ := artifact_integer(artifact, true, 0)
	first_scope := aggregate_member_scope(t, artifact)
	second_scope := aggregate_member_scope(t, artifact)
	first, _ := artifact_enum(artifact, first_scope, base)
	second, _ := artifact_enum(artifact, second_scope, base)
	entries_a := [?]Enum_Entry{{name = "Shared"}, {name = "Only_First"}}
	entries_b := [?]Enum_Entry{{name = "Shared"}}
	diagnostics: aggregate_case
	_, err_a := check_enum_values(artifact, first, entries_a[:], test_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	_, err_b := check_enum_values(artifact, second, entries_b[:], test_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err_a, Error.None)
	testing.expect_value(t, err_b, Error.None)
	union_scope := aggregate_member_scope(t, artifact)
	union_type, _ := artifact_union(artifact, union_scope)
	variants := [?]Union_Variant{{type = first}, {type = second}, {type = base}}
	_, variants_error := check_union_variants(artifact, union_type, variants[:], diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, variants_error, Error.None)
	selected, count, err := implicit_union_enum_member(artifact, union_type, "Only_First")
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, selected.type, first)
	testing.expect(t, selected.constant != 0)
	tied, tied_count, tied_error := implicit_union_enum_member(artifact, union_type, "Shared")
	testing.expect_value(t, tied_error, Error.None)
	testing.expect_value(t, tied_count, 2)
	testing.expect_value(t, tied.type, Type_ID(0))
	_, missing_count, missing_error := implicit_union_enum_member(artifact, union_type, "Missing")
	testing.expect_value(t, missing_error, Error.None)
	testing.expect_value(t, missing_count, 0)
}

@(test)
selects_through_pointers_and_usings :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	node, _, f32 := select_struct_fixture(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	boolean := operator_bool(t, artifact)
	if node == 0 || f32 == 0 || i32 == 0 || boolean == 0 {
		return
	}
	single, _ := artifact_pointer(artifact, node)
	double, _ := artifact_pointer(artifact, single)
	if single == 0 || double == 0 {
		return
	}
	diagnostics: select_case
	through, _, through_error := check_select(artifact, Operand{type = single}, "y", false, {}, {}, "p", "S", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, through_error, Error.None)
	testing.expect_value(t, through.type, f32)
	deep_diagnostics: select_case
	_, deep_found, deep_error := check_select(artifact, Operand{type = double}, "y", false, {}, {}, "p", "S", select_description(), scratch, deep_diagnostics.messages[:], deep_diagnostics.labels[:], deep_diagnostics.text[:])
	testing.expect_value(t, deep_error, Error.None)
	testing.expect_value(t, deep_found, 1)
	testing.expect_value(t, deep_diagnostics.messages[0].code, "SEM011")
	root, _ := artifact_scope(artifact, 0, .Package)
	inner_fields, _ := artifact_scope(artifact, root, .Block)
	inner, _ := artifact_struct(artifact, inner_fields)
	inner_value, _ := artifact_symbol(artifact, "a", inner_fields, .Variable, i32, false, {})
	outer_fields, _ := artifact_scope(artifact, root, .Block)
	outer, _ := artifact_struct(artifact, outer_fields)
	embedded, _ := artifact_symbol(artifact, "inner", outer_fields, .Variable, inner, false, {})
	edge_error := artifact_using(artifact, outer_fields, inner_fields, embedded, {})
	testing.expect_value(t, edge_error, Error.None)
	if inner == 0 || inner_value == 0 || outer == 0 || embedded == 0 {
		return
	}
	promoted_diagnostics: select_case
	promoted, _, promoted_error := check_select(artifact, Operand{type = outer}, "a", false, {}, {}, "o", "O", select_description(), scratch, promoted_diagnostics.messages[:], promoted_diagnostics.labels[:], promoted_diagnostics.text[:])
	testing.expect_value(t, promoted_error, Error.None)
	testing.expect_value(t, promoted.type, i32)
	named_diagnostics: select_case
	named, _, named_error := check_select(artifact, Operand{type = outer}, "inner", false, {}, {}, "o", "O", select_description(), scratch, named_diagnostics.messages[:], named_diagnostics.labels[:], named_diagnostics.text[:])
	testing.expect_value(t, named_error, Error.None)
	testing.expect_value(t, named.type, inner)
	union_diagnostics: select_case
	tagged, _ := artifact_union(artifact, outer_fields)
	_, union_found, union_error := check_select(artifact, Operand{type = tagged}, "a", false, {}, {}, "o", "O", select_description(), scratch, union_diagnostics.messages[:], union_diagnostics.labels[:], union_diagnostics.text[:])
	testing.expect_value(t, union_error, Error.None)
	testing.expect_value(t, union_found, 1)
	testing.expect_value(t, union_diagnostics.messages[0].code, "SEM011")
	scalar_diagnostics: select_case
	_, scalar_found, scalar_error := check_select(artifact, Operand{type = i32}, "x", false, {}, {}, "n", "", select_description(), scratch, scalar_diagnostics.messages[:], scalar_diagnostics.labels[:], scalar_diagnostics.text[:])
	testing.expect_value(t, scalar_error, Error.None)
	testing.expect_value(t, scalar_found, 1)
	testing.expect_value(t, scalar_diagnostics.messages[0].message, "'n' of type 'i32' has no field 'x'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
select_respects_external_privacy :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	node, _ := artifact_struct(artifact, fields)
	hidden, _ := artifact_symbol(artifact, "secret", fields, .Variable, node, true, {})
	if node == 0 || hidden == 0 {
		return
	}
	diagnostics: select_case
	inside, _, inside_error := check_select(artifact, Operand{type = node}, "secret", false, {}, {}, "n", "N", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, inside_error, Error.None)
	testing.expect_value(t, inside.type, node)
	outside_diagnostics: select_case
	_, outside_found, outside_error := check_select(artifact, Operand{type = node}, "secret", true, {}, {}, "n", "N", select_description(), scratch, outside_diagnostics.messages[:], outside_diagnostics.labels[:], outside_diagnostics.text[:])
	testing.expect_value(t, outside_error, Error.None)
	testing.expect_value(t, outside_found, 1)
	testing.expect_value(t, outside_diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
index_type_value_reports_ambiguous_use :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	array, _ := artifact_array(artifact, integer, 2)
	diagnostics: select_case
	result, found, err := check_index(artifact, Operand{type = array}, {}, {}, source.Span{1, 2, 5}, {}, "int", "a", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true, false, true)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, result.type, integer)
	testing.expect_value(t, diagnostics.messages[0].message, "'int' is not an expression but a type, in this context it is ambiguous")
}

@(test)
slice_type_bound_reports_and_checks_order :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	slice, _ := artifact_slice(artifact, integer)
	two := operator_const(t, artifact, 0, "2")
	diagnostics: select_case
	_, found, err := check_slice(artifact, Operand{type = slice}, Operand{constant = two}, nil, source.Span{1, 0, 10}, {}, source.Span{1, 5, 8}, {}, "2", "int", "s", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true, false, false, false, true)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, diagnostics.messages[0].message, "'int' is not an expression but a type, in this context it is ambiguous")
	testing.expect_value(t, diagnostics.messages[1].message, "Invalid slice indices: [2 > 0]")
}

@(test)
slice_untyped_nil_bounds_report_independently :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	slice, _ := artifact_slice(artifact, integer)
	diagnostics: select_case
	result, found, err := check_slice(artifact, Operand{type = slice}, nil, nil, {}, source.Span{1, 2, 5}, source.Span{1, 6, 11}, {}, "nil", "(nil)", "s", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], false, true, true)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, result.type, slice)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, diagnostics.messages[1].message, "Cannot convert untyped value '(nil)' to 'int' from 'untyped nil'")
}

@(test)
index_untyped_nil_checks_array_and_map_keys :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	array, _ := artifact_array(artifact, integer, 2)
	pointer, _ := artifact_pointer(artifact, integer)
	int_map, _ := artifact_map(artifact, integer, integer)
	ptr_map, _ := artifact_map(artifact, pointer, integer)
	cases := [?]struct {base: Type_ID, found: int, message: string}{
		{array, 1, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'"},
		{int_map, 1, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'"},
		{ptr_map, 0, ""},
	}
	for item in cases {
		diagnostics: select_case
		result, found, err := check_index(artifact, Operand{type = item.base}, {}, {}, {}, {}, "nil", "a", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true, true)
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, item.found)
		testing.expect_value(t, result.type, integer)
		if item.found > 0 { testing.expect_value(t, diagnostics.messages[0].message, item.message) }
	}
}

@(test)
index_untyped_booleans_report_conversion :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	array, _ := artifact_array(artifact, integer, 2)
	truth, _ := artifact_constant_boolean(artifact, 0, "true")
	falsehood, _ := artifact_constant_boolean(artifact, 0, "false")
	cases := [?]struct {value: Operand, spelling, message: string}{
		{{constant = truth}, "true", "Cannot convert untyped value 'true' to 'int' from 'untyped bool'"},
		{{constant = falsehood}, "false", "Cannot convert untyped value 'false' to 'int' from 'untyped bool' - Did you want '{}'?"},
		{{type = boolean, boolean_result = true}, "i == 1", "Cannot convert untyped value 'i == 1' to 'int' from 'untyped bool'"},
	}
	for item in cases {
		diagnostics: select_case
		result, found, err := check_index(artifact, Operand{type = array}, item.value, {}, {}, {}, item.spelling, "a", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		testing.expect_value(t, result.type, integer)
		testing.expect_value(t, diagnostics.messages[0].message, item.message)
	}
}

@(test)
indexes_arrays_with_bounds :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	i32 := operator_int(t, artifact, true, 32)
	f32, _ := artifact_float(artifact, 32)
	array, _ := artifact_array(artifact, i32, 3)
	if boolean == 0 || i32 == 0 || f32 == 0 || array == 0 {
		return
	}
	first := Operand{constant = operator_const(t, artifact, 0, "0")}
	diagnostics: select_case
	head, _, head_error := check_index(artifact, Operand{type = array}, first, {}, {}, {}, "0", "", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, head_error, Error.None)
	testing.expect_value(t, head.type, i32)
	last := Operand{constant = operator_const(t, artifact, 0, "2")}
	tail, _, tail_error := check_index(artifact, Operand{type = array}, last, {}, {}, {}, "2", "", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, tail_error, Error.None)
	testing.expect_value(t, tail.type, i32)
	wide_diagnostics: select_case
	wide_index := source.Span{0, 10, 11}
	_, wide_found, wide_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "3")}, {}, wide_index, source.Span{0, 4, 8}, "3", "", "", "", select_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].code, "SEM012")
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Index '3' is out of bounds range 0..<3, got 3")
	testing.expect_value(t, wide_diagnostics.messages[0].primary, wide_index)
	negative_diagnostics: select_case
	_, negative_found, negative_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "-1")}, {}, {}, {}, "-1", "", "", "", select_description(), scratch, negative_diagnostics.messages[:], negative_diagnostics.labels[:], negative_diagnostics.text[:])
	testing.expect_value(t, negative_error, Error.None)
	testing.expect_value(t, negative_found, 1)
	testing.expect_value(t, negative_diagnostics.messages[0].message, "Index '-1' cannot be a negative value, got -1")
	word_diagnostics: select_case
	_, word_found, word_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_string_const(t, artifact, 0, "a")}, {}, {}, {}, "\"a\"", "", "", "", select_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:])
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 1)
	testing.expect_value(t, word_diagnostics.messages[0].message, "Cannot convert '\"a\"' to 'int' from 'untyped string', got \"a\"")
	fraction_diagnostics: select_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	_, fraction_found, fraction_error := check_index(artifact, Operand{type = array}, Operand{constant = half}, {}, {}, {}, "3.0 / 2", "", "", "", select_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "'3.0 / 2' truncated to 'int', got 3.0/2")
	huge_diagnostics: select_case
	_, huge_found, huge_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "99999999999999999999999999")}, {}, {}, {}, "99999999999999999999999999", "", "", "", select_description(), scratch, huge_diagnostics.messages[:], huge_diagnostics.labels[:], huge_diagnostics.text[:])
	testing.expect_value(t, huge_error, Error.None)
	testing.expect_value(t, huge_found, 1)
	testing.expect_value(t, huge_diagnostics.messages[0].message, "Cannot convert numeric value '99999999999999999999999999' from '99999999999999999999999999' to 'int' from 'untyped integer'")
	testing.expect_value(t, huge_diagnostics.messages[0].notes[0], "\tThe maximum value that can be represented by 'int' is '9223372036854775807'")
	float_diagnostics: select_case
	one_half, _ := artifact_constant_bits(artifact, f32, 32, 0x3F000000)
	_, float_found, float_error := check_index(artifact, Operand{type = array}, Operand{type = f32, constant = one_half}, {}, {}, {}, "h", "", "", "", select_description(), scratch, float_diagnostics.messages[:], float_diagnostics.labels[:], float_diagnostics.text[:])
	testing.expect_value(t, float_error, Error.None)
	testing.expect_value(t, float_found, 1)
	testing.expect_value(t, float_diagnostics.messages[0].message, "Index 'h' must be an integer, got f32")
	runtime_diagnostics: select_case
	cursor := Operand{type = i32}
	moved, _, moved_error := check_index(artifact, Operand{type = array}, cursor, {}, {}, {}, "i", "", "", "", select_description(), scratch, runtime_diagnostics.messages[:], runtime_diagnostics.labels[:], runtime_diagnostics.text[:])
	testing.expect_value(t, moved_error, Error.None)
	testing.expect_value(t, moved.type, i32)
	entire_diagnostics: select_case
	two, _ := artifact_constant_rational(artifact, 0, "20/10")
	entire, _, entire_error := check_index(artifact, Operand{type = array}, Operand{constant = two}, {}, {}, {}, "2.0", "", "", "", select_description(), scratch, entire_diagnostics.messages[:], entire_diagnostics.labels[:], entire_diagnostics.text[:])
	testing.expect_value(t, entire_error, Error.None)
	testing.expect_value(t, entire.type, i32)
	far_diagnostics: select_case
	nine, _ := artifact_constant_rational(artifact, 0, "90/10")
	_, far_found, far_error := check_index(artifact, Operand{type = array}, Operand{constant = nine}, {}, {}, {}, "9.0", "", "", "", select_description(), scratch, far_diagnostics.messages[:], far_diagnostics.labels[:], far_diagnostics.text[:])
	testing.expect_value(t, far_error, Error.None)
	testing.expect_value(t, far_found, 1)
	testing.expect_value(t, far_diagnostics.messages[0].message, "Index '9.0' is out of bounds range 0..<3, got 9")
	under_diagnostics: select_case
	neg_two, _ := artifact_constant_rational(artifact, 0, "-20/10")
	_, under_found, under_error := check_index(artifact, Operand{type = array}, Operand{constant = neg_two}, {}, {}, {}, "-2.0", "", "", "", select_description(), scratch, under_diagnostics.messages[:], under_diagnostics.labels[:], under_diagnostics.text[:])
	testing.expect_value(t, under_error, Error.None)
	testing.expect_value(t, under_found, 1)
	testing.expect_value(t, under_diagnostics.messages[0].message, "Index '-2.0' cannot be a negative value, got -2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
indexes_answer_bounds_without_findings_when_disabled :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	array, _ := artifact_array(artifact, i32, 3)
	if i32 == 0 || array == 0 {
		return
	}
	wide_diagnostics: select_case
	wide, wide_found, wide_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "5")}, {}, {}, {}, "5", "", "", "", select_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:], false)
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 0)
	testing.expect_value(t, wide.type, i32)
	negative_diagnostics: select_case
	negative, negative_found, negative_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "-1")}, {}, {}, {}, "-1", "", "", "", select_description(), scratch, negative_diagnostics.messages[:], negative_diagnostics.labels[:], negative_diagnostics.text[:], false)
	testing.expect_value(t, negative_error, Error.None)
	testing.expect_value(t, negative_found, 0)
	testing.expect_value(t, negative.type, i32)
	// Conversions still report with bounds disabled.
	word_diagnostics: select_case
	_, word_found, word_error := check_index(artifact, Operand{type = array}, Operand{constant = operator_string_const(t, artifact, 0, "a")}, {}, {}, {}, "\"a\"", "", "", "", select_description(), scratch, word_diagnostics.messages[:], word_diagnostics.labels[:], word_diagnostics.text[:], false)
	testing.expect_value(t, word_error, Error.None)
	testing.expect_value(t, word_found, 1)
	testing.expect_value(t, word_diagnostics.messages[0].code, "SEM012")
	// Slice order stays silent with bounds disabled.
	order_diagnostics: select_case
	ordered, order_found, order_error := check_slice(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "5")}, Operand{constant = operator_const(t, artifact, 0, "9")}, {}, {}, {}, {}, "5", "9", "", "", select_description(), scratch, order_diagnostics.messages[:], order_diagnostics.labels[:], order_diagnostics.text[:], false)
	testing.expect_value(t, order_error, Error.None)
	testing.expect_value(t, order_found, 0)
	_ = ordered
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
indexes_slices_strings_and_maps :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	slice, _ := artifact_slice(artifact, i32)
	table, _ := artifact_map(artifact, string_type, i32)
	if i32 == 0 || string_type == 0 || slice == 0 || table == 0 {
		return
	}
	far := Operand{constant = operator_const(t, artifact, 0, "10")}
	diagnostics: select_case
	open, _, open_error := check_index(artifact, Operand{type = slice}, far, {}, {}, {}, "10", "", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, open_error, Error.None)
	testing.expect_value(t, open.type, i32)
	backwards_diagnostics: select_case
	_, backwards_found, backwards_error := check_index(artifact, Operand{type = slice}, Operand{constant = operator_const(t, artifact, 0, "-1")}, {}, {}, {}, "-1", "", "", "", select_description(), scratch, backwards_diagnostics.messages[:], backwards_diagnostics.labels[:], backwards_diagnostics.text[:])
	testing.expect_value(t, backwards_error, Error.None)
	testing.expect_value(t, backwards_found, 1)
	testing.expect_value(t, backwards_diagnostics.messages[0].message, "Index '-1' cannot be a negative value, got -1")
	word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "hello")}
	letter_diagnostics: select_case
	letter, _, letter_error := check_index(artifact, word, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, {}, {}, "1", "", "", "", select_description(), scratch, letter_diagnostics.messages[:], letter_diagnostics.labels[:], letter_diagnostics.text[:])
	testing.expect_value(t, letter_error, Error.None)
	letter_info, _ := type_info(artifact, letter.type)
	testing.expect_value(t, letter_info.kind, Type_Kind.Integer)
	testing.expect_value(t, letter_info.signed, false)
	testing.expect_value(t, letter_info.bits, u16(8))
	past_diagnostics: select_case
	past, _, past_error := check_index(artifact, word, Operand{constant = operator_const(t, artifact, 0, "5")}, {}, {}, {}, "5", "", "", "", select_description(), scratch, past_diagnostics.messages[:], past_diagnostics.labels[:], past_diagnostics.text[:])
	testing.expect_value(t, past_error, Error.None)
	past_info, _ := type_info(artifact, past.type)
	testing.expect_value(t, past_info.kind, Type_Kind.Integer)
	testing.expect_value(t, past_info.bits, u16(8))
	key := Operand{constant = operator_string_const(t, artifact, 0, "k")}
	entry_diagnostics: select_case
	entry, _, entry_error := check_index(artifact, Operand{type = table}, key, {}, {}, {}, "\"k\"", "", "", "", select_description(), scratch, entry_diagnostics.messages[:], entry_diagnostics.labels[:], entry_diagnostics.text[:])
	testing.expect_value(t, entry_error, Error.None)
	testing.expect_value(t, entry.type, i32)
	bad_key_diagnostics: select_case
	_, bad_key_found, bad_key_error := check_index(artifact, Operand{type = table}, Operand{constant = operator_const(t, artifact, 0, "1")}, {}, {}, {}, "1", "", "", "", select_description(), scratch, bad_key_diagnostics.messages[:], bad_key_diagnostics.labels[:], bad_key_diagnostics.text[:])
	testing.expect_value(t, bad_key_error, Error.None)
	testing.expect_value(t, bad_key_found, 1)
	testing.expect_value(t, bad_key_diagnostics.messages[0].message, "Cannot convert '1' to 'string' from 'untyped integer', got 1")
	clash_diagnostics: select_case
	_, clash_found, clash_error := check_index(artifact, Operand{type = table}, Operand{type = i32}, {}, {}, {}, "i", "", "", "", select_description(), scratch, clash_diagnostics.messages[:], clash_diagnostics.labels[:], clash_diagnostics.text[:])
	testing.expect_value(t, clash_error, Error.None)
	testing.expect_value(t, clash_found, 1)
	testing.expect_value(t, clash_diagnostics.messages[0].code, "SEM012")
	testing.expect_value(t, clash_diagnostics.messages[0].message, "Cannot assign value 'i' of type 'i32' to 'string' in a map index")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
indexes_dereference_arrays_and_reject_the_rest :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	array, _ := artifact_array(artifact, i32, 3)
	reference, _ := artifact_pointer(artifact, array)
	scalar, _ := artifact_pointer(artifact, i32)
	if i32 == 0 || array == 0 || reference == 0 || scalar == 0 {
		return
	}
	zero := Operand{constant = operator_const(t, artifact, 0, "0")}
	diagnostics: select_case
	first, _, first_error := check_index(artifact, Operand{type = reference}, zero, {}, {}, {}, "0", "p", "^[3]i32", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, first.type, i32)
	thin_diagnostics: select_case
	thin_base := source.Span{0, 4, 8}
	_, thin_found, thin_error := check_index(artifact, Operand{type = scalar}, zero, {}, source.Span{0, 10, 11}, thin_base, "0", "p", "^i32", "", select_description(), scratch, thin_diagnostics.messages[:], thin_diagnostics.labels[:], thin_diagnostics.text[:])
	testing.expect_value(t, thin_error, Error.None)
	testing.expect_value(t, thin_found, 1)
	testing.expect_value(t, thin_diagnostics.messages[0].code, "SEM012")
	testing.expect_value(t, thin_diagnostics.messages[0].message, "Cannot index 'p' of type '^i32'")
	testing.expect_value(t, thin_diagnostics.messages[0].primary, thin_base)
	plain_diagnostics: select_case
	_, plain_found, plain_error := check_index(artifact, Operand{type = i32}, zero, {}, {}, {}, "0", "n", "", "", select_description(), scratch, plain_diagnostics.messages[:], plain_diagnostics.labels[:], plain_diagnostics.text[:])
	testing.expect_value(t, plain_error, Error.None)
	testing.expect_value(t, plain_found, 1)
	testing.expect_value(t, plain_diagnostics.messages[0].message, "Cannot index 'n' of type 'i32'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
slices_arrays_with_inclusive_bounds :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	array, _ := artifact_array(artifact, i32, 3)
	if i32 == 0 || array == 0 {
		return
	}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	two := Operand{constant = operator_const(t, artifact, 0, "2")}
	diagnostics: select_case
	part, _, part_error := check_slice(artifact, Operand{type = array}, one, two, {}, {}, {}, {}, "1", "2", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, part_error, Error.None)
	part_info, _ := type_info(artifact, part.type)
	testing.expect_value(t, part_info.kind, Type_Kind.Slice)
	testing.expect_value(t, part_info.elem_a, i32)
	full_diagnostics: select_case
	full, _, full_error := check_slice(artifact, Operand{type = array}, nil, nil, {}, {}, {}, {}, "", "", "", "", select_description(), scratch, full_diagnostics.messages[:], full_diagnostics.labels[:], full_diagnostics.text[:])
	testing.expect_value(t, full_error, Error.None)
	full_info, _ := type_info(artifact, full.type)
	testing.expect_value(t, full_info.kind, Type_Kind.Slice)
	testing.expect_value(t, full_info.elem_a, i32)
	wide_diagnostics: select_case
	_, wide_found, wide_error := check_slice(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "0")}, Operand{constant = operator_const(t, artifact, 0, "5")}, {}, {}, {}, {}, "0", "5", "", "", select_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide_found, 1)
	testing.expect_value(t, wide_diagnostics.messages[0].message, "Index '5' is out of bounds range 0..=3, got 5")
	empty_diagnostics: select_case
	five := Operand{constant = operator_const(t, artifact, 0, "5")}
	_, empty_found, empty_error := check_slice(artifact, Operand{type = array}, five, five, {}, {}, {}, {}, "5", "5", "", "", select_description(), scratch, empty_diagnostics.messages[:], empty_diagnostics.labels[:], empty_diagnostics.text[:])
	testing.expect_value(t, empty_error, Error.None)
	testing.expect_value(t, empty_found, 2)
	testing.expect_value(t, empty_diagnostics.messages[0].message, "Index '5' is out of bounds range 0..=3, got 5")
	testing.expect_value(t, empty_diagnostics.messages[1].message, "Index '5' is out of bounds range 0..=3, got 5")
	backwards_diagnostics: select_case
	_, backwards_found, backwards_error := check_slice(artifact, Operand{type = array}, two, one, source.Span{0, 0, 20}, source.Span{0, 0, 5}, source.Span{0, 0, 9}, source.Span{0, 0, 4}, "2", "1", "", "", select_description(), scratch, backwards_diagnostics.messages[:], backwards_diagnostics.labels[:], backwards_diagnostics.text[:])
	testing.expect_value(t, backwards_error, Error.None)
	testing.expect_value(t, backwards_found, 1)
	testing.expect_value(t, backwards_diagnostics.messages[0].message, "Invalid slice indices: [2 > 1]")
	testing.expect_value(t, backwards_diagnostics.messages[0].primary.start, u64(19))
	testing.expect_value(t, backwards_diagnostics.messages[0].primary.end, u64(19))
	negative_diagnostics: select_case
	_, negative_found, negative_error := check_slice(artifact, Operand{type = array}, Operand{constant = operator_const(t, artifact, 0, "-1")}, two, {}, {}, {}, {}, "-1", "2", "", "", select_description(), scratch, negative_diagnostics.messages[:], negative_diagnostics.labels[:], negative_diagnostics.text[:])
	testing.expect_value(t, negative_error, Error.None)
	testing.expect_value(t, negative_found, 1)
	testing.expect_value(t, negative_diagnostics.messages[0].message, "Index '-1' cannot be a negative value, got -1")
	fraction_diagnostics: select_case
	half, _ := artifact_constant_rational(artifact, 0, "3/2")
	_, fraction_found, fraction_error := check_slice(artifact, Operand{type = array}, Operand{constant = half}, two, {}, {}, {}, {}, "3.0 / 2", "2", "", "", select_description(), scratch, fraction_diagnostics.messages[:], fraction_diagnostics.labels[:], fraction_diagnostics.text[:])
	testing.expect_value(t, fraction_error, Error.None)
	testing.expect_value(t, fraction_found, 1)
	testing.expect_value(t, fraction_diagnostics.messages[0].message, "'3.0 / 2' truncated to 'int', got 3.0/2")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
slices_strings_and_slices_lightly :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i32 := operator_int(t, artifact, true, 32)
	string_type := operator_string(t, artifact)
	array, _ := artifact_array(artifact, i32, 3)
	slice, _ := artifact_slice(artifact, i32)
	reference, _ := artifact_pointer(artifact, array)
	table, _ := artifact_map(artifact, string_type, i32)
	if i32 == 0 || string_type == 0 || array == 0 || slice == 0 || reference == 0 || table == 0 {
		return
	}
	word := Operand{type = string_type, constant = operator_string_const(t, artifact, string_type, "hello")}
	one := Operand{constant = operator_const(t, artifact, 0, "1")}
	two := Operand{constant = operator_const(t, artifact, 0, "2")}
	diagnostics: select_case
	part, _, part_error := check_slice(artifact, word, one, two, {}, {}, {}, {}, "1", "2", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, part_error, Error.None)
	testing.expect_value(t, part.type, string_type)
	testing.expect_value(t, operator_text(t, artifact, part.constant), "e")
	wide_diagnostics: select_case
	wide, _, wide_error := check_slice(artifact, word, Operand{constant = operator_const(t, artifact, 0, "0")}, Operand{constant = operator_const(t, artifact, 0, "9")}, {}, {}, {}, {}, "0", "9", "", "", select_description(), scratch, wide_diagnostics.messages[:], wide_diagnostics.labels[:], wide_diagnostics.text[:])
	testing.expect_value(t, wide_error, Error.None)
	testing.expect_value(t, wide.type, string_type)
	testing.expect_value(t, wide.constant, Constant_ID(0))
	backwards_diagnostics: select_case
	_, backwards_found, backwards_error := check_slice(artifact, word, two, one, {}, {}, {}, {}, "2", "1", "", "", select_description(), scratch, backwards_diagnostics.messages[:], backwards_diagnostics.labels[:], backwards_diagnostics.text[:])
	testing.expect_value(t, backwards_error, Error.None)
	testing.expect_value(t, backwards_found, 1)
	testing.expect_value(t, backwards_diagnostics.messages[0].message, "Invalid slice indices: [2 > 1]")
	open_diagnostics: select_case
	open, _, open_error := check_slice(artifact, Operand{type = slice}, one, Operand{constant = operator_const(t, artifact, 0, "9")}, {}, {}, {}, {}, "1", "9", "", "", select_description(), scratch, open_diagnostics.messages[:], open_diagnostics.labels[:], open_diagnostics.text[:])
	testing.expect_value(t, open_error, Error.None)
	testing.expect_value(t, open.type, slice)
	pointed_diagnostics: select_case
	pointed, _, pointed_error := check_slice(artifact, Operand{type = reference}, one, two, {}, {}, {}, {}, "1", "2", "", "", select_description(), scratch, pointed_diagnostics.messages[:], pointed_diagnostics.labels[:], pointed_diagnostics.text[:])
	testing.expect_value(t, pointed_error, Error.None)
	pointed_info, _ := type_info(artifact, pointed.type)
	testing.expect_value(t, pointed_info.kind, Type_Kind.Slice)
	testing.expect_value(t, pointed_info.elem_a, i32)
	table_diagnostics: select_case
	_, table_found, table_error := check_slice(artifact, Operand{type = table}, one, two, {}, {}, {}, {}, "1", "2", "m", "map[string]int", select_description(), scratch, table_diagnostics.messages[:], table_diagnostics.labels[:], table_diagnostics.text[:])
	testing.expect_value(t, table_error, Error.None)
	testing.expect_value(t, table_found, 1)
	testing.expect_value(t, table_diagnostics.messages[0].message, "Cannot slice 'm' of type 'map[string]int'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
swizzles_array_elements :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	quad, _ := artifact_array(artifact, f32, 4)
	if f32 == 0 || quad == 0 {
		return
	}
	diagnostics: select_case
	first, first_found, first_error := check_select(artifact, Operand{type = quad}, "x", false, {}, {}, "v", "[4]f32", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, first_error, Error.None)
	testing.expect_value(t, first_found, 0)
	testing.expect_value(t, first.type, f32)
	last_diagnostics: select_case
	last, _, last_error := check_select(artifact, Operand{type = quad}, "w", false, {}, {}, "v", "[4]f32", select_description(), scratch, last_diagnostics.messages[:], last_diagnostics.labels[:], last_diagnostics.text[:])
	testing.expect_value(t, last_error, Error.None)
	testing.expect_value(t, last.type, f32)
	red_diagnostics: select_case
	red, _, red_error := check_select(artifact, Operand{type = quad}, "r", false, {}, {}, "v", "[4]f32", select_description(), scratch, red_diagnostics.messages[:], red_diagnostics.labels[:], red_diagnostics.text[:])
	testing.expect_value(t, red_error, Error.None)
	testing.expect_value(t, red.type, f32)
	pair_diagnostics: select_case
	pair, pair_found, pair_error := check_select(artifact, Operand{type = quad}, "xy", false, {}, {}, "v", "[4]f32", select_description(), scratch, pair_diagnostics.messages[:], pair_diagnostics.labels[:], pair_diagnostics.text[:])
	testing.expect_value(t, pair_error, Error.None)
	testing.expect_value(t, pair_found, 0)
	pair_info, _ := type_info(artifact, pair.type)
	testing.expect_value(t, pair_info.kind, Type_Kind.Array)
	testing.expect_value(t, pair_info.count, u64(2))
	testing.expect_value(t, pair_info.elem_a, f32)
	triple_diagnostics: select_case
	triple, _, triple_error := check_select(artifact, Operand{type = quad}, "zyx", false, {}, {}, "v", "[4]f32", select_description(), scratch, triple_diagnostics.messages[:], triple_diagnostics.labels[:], triple_diagnostics.text[:])
	testing.expect_value(t, triple_error, Error.None)
	triple_info, _ := type_info(artifact, triple.type)
	testing.expect_value(t, triple_info.kind, Type_Kind.Array)
	testing.expect_value(t, triple_info.count, u64(3))
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
swizzles_reject_bad_letters :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	quad, _ := artifact_array(artifact, f32, 4)
	if f32 == 0 || quad == 0 {
		return
	}
	diagnostics: select_case
	_, found, check_error := check_select(artifact, Operand{type = quad}, "q", false, {}, {}, "v", "[4]f32", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, diagnostics.messages[0].message, "'v' of type '[4]f32' has no field 'q'")
	loud_diagnostics: select_case
	_, loud_found, loud_error := check_select(artifact, Operand{type = quad}, "X", false, {}, {}, "v", "[4]f32", select_description(), scratch, loud_diagnostics.messages[:], loud_diagnostics.labels[:], loud_diagnostics.text[:])
	testing.expect_value(t, loud_error, Error.None)
	testing.expect_value(t, loud_found, 1)
	testing.expect_value(t, loud_diagnostics.messages[0].message, "'v' of type '[4]f32' has no field 'X'")
	mixed_diagnostics: select_case
	_, mixed_found, mixed_error := check_select(artifact, Operand{type = quad}, "xq", false, {}, {}, "v", "[4]f32", select_description(), scratch, mixed_diagnostics.messages[:], mixed_diagnostics.labels[:], mixed_diagnostics.text[:])
	testing.expect_value(t, mixed_error, Error.None)
	testing.expect_value(t, mixed_found, 1)
	testing.expect_value(t, mixed_diagnostics.messages[0].message, "'v' of type '[4]f32' has no field 'xq'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
swizzles_check_bounds_and_bases :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	pair, _ := artifact_array(artifact, f32, 2)
	reference, _ := artifact_pointer(artifact, pair)
	span, _ := artifact_slice(artifact, f32)
	if f32 == 0 || pair == 0 || reference == 0 || span == 0 {
		return
	}
	diagnostics: select_case
	_, found, check_error := check_select(artifact, Operand{type = pair}, "z", false, {}, {}, "v", "[2]f32", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, diagnostics.messages[0].message, "'v' of type '[2]f32' has no field 'z'")
	pointed_diagnostics: select_case
	pointed, pointed_found, pointed_error := check_select(artifact, Operand{type = reference}, "y", false, {}, {}, "p", "[2]f32", select_description(), scratch, pointed_diagnostics.messages[:], pointed_diagnostics.labels[:], pointed_diagnostics.text[:])
	testing.expect_value(t, pointed_error, Error.None)
	testing.expect_value(t, pointed_found, 0)
	testing.expect_value(t, pointed.type, f32)
	flat_diagnostics: select_case
	_, flat_found, flat_error := check_select(artifact, Operand{type = span}, "x", false, {}, {}, "s", "[]f32", select_description(), scratch, flat_diagnostics.messages[:], flat_diagnostics.labels[:], flat_diagnostics.text[:])
	testing.expect_value(t, flat_error, Error.None)
	testing.expect_value(t, flat_found, 1)
	testing.expect_value(t, flat_diagnostics.messages[0].message, "'s' of type '[]f32' has no field 'x'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
selects_report_call_bases :: proc(t: ^testing.T) {
	diagnostics: select_case
	found, check_error := check_select_void_base({}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, check_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot use a selector expression on 0-value expression")
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	signed := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	if signed == 0 || boolean == 0 {
		return
	}
	field_diagnostics: select_case
	results := [?]Type_ID{signed, boolean}
	field_found, field_error := check_select_call_field(artifact, {}, "two(1)", results[:], "x", scratch, field_diagnostics.messages[:], field_diagnostics.labels[:], field_diagnostics.text[:])
	testing.expect_value(t, field_error, Error.None)
	testing.expect_value(t, field_found, 1)
	testing.expect_value(t, field_diagnostics.messages[0].code, "SEM011")
	testing.expect_value(t, field_diagnostics.messages[0].message, "'two(1)' of type 'int, bool' has no field 'x'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(private="package")
select_union_fixture :: proc(t: ^testing.T, artifact: Artifact, variants: []Type_ID) -> Type_ID {
	root, _ := artifact_scope(artifact, 0, .Package)
	fields, _ := artifact_scope(artifact, root, .Block)
	made, _ := artifact_union(artifact, fields)
	if made == 0 || fields == 0 {
		return 0
	}
	entries := make([]Union_Variant, len(variants), context.allocator)
	defer delete(entries, context.allocator)
	for variant, i in variants {
		entries[i] = Union_Variant{type = variant}
	}
	diagnostics: select_case
	found, variant_error := check_union_variants(artifact, made, entries, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	if found != 0 || variant_error != .None {
		return 0
	}
	return made
}

@(test)
matrix_single_index_answers_rows :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, f32, 2, 3)
	one := operator_const(t, artifact, 0, "1")
	if f32 == 0 || made == 0 || one == 0 {
		return
	}
	diagnostics: select_case
	answer, found, answer_error := check_index(artifact, Operand{type = made}, Operand{constant = one}, {}, {}, {}, "1", "m", "", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true)
	testing.expect_value(t, answer_error, Error.None)
	testing.expect_value(t, found, 0)
	info, _ := type_info(artifact, answer.type)
	testing.expect(t, info.kind == .Array)
	testing.expect_value(t, info.count, u64(3))
	testing.expect_value(t, info.elem_a, f32)
	oob := operator_const(t, artifact, 0, "9")
	oob_diagnostics: select_case
	_, oob_found, oob_error := check_index(artifact, Operand{type = made}, Operand{constant = oob}, {}, {}, {}, "9", "m", "", "", select_description(), scratch, oob_diagnostics.messages[:], oob_diagnostics.labels[:], oob_diagnostics.text[:], true)
	testing.expect_value(t, oob_error, Error.None)
	testing.expect_value(t, oob_found, 1)
	testing.expect_value(t, oob_diagnostics.messages[0].code, "SEM012")
	testing.expect_value(t, oob_diagnostics.messages[0].message, "Index '9' is out of bounds range 0..<2, got 9")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
matrix_index_shape_crosses_distinct_pointer :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, f32, 2, 2)
	distinct_matrix, _ := artifact_distinct(artifact, made)
	pointer, _ := artifact_pointer(artifact, distinct_matrix)
	distinct_pointer, _ := artifact_distinct(artifact, pointer)
	elem, through, err := matrix_index_base_type(artifact, distinct_pointer)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, elem, f32)
	testing.expect(t, through)
	double, _ := artifact_pointer(artifact, pointer)
	invalid, _, invalid_err := matrix_index_base_type(artifact, double)
	testing.expect_value(t, invalid_err, Error.None)
	testing.expect_value(t, invalid, Type_ID(0))
	_, _, missing_err := matrix_index_base_type(artifact, 0)
	testing.expect_value(t, missing_err, Error.Invalid_Type)
}

@(test)
matrix_index_untyped_base_remains_source_error :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	value := operator_const(t, artifact, 0, "1")
	diagnostics: select_case
	_, found, err := check_matrix_index(artifact, Operand{constant = value}, {}, {}, {}, {}, {}, {}, "", "", "x", "", select_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
}

@(test)
matrix_scalar_constant_base_reports_domain :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	value := operator_const(t, artifact, 0, "15")
	diagnostics: select_case
	found, err := check_matrix_constant_base(artifact, Operand{constant = value}, "0x0F", source.Span{1, 2, 6}, select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot use matrix indexing on constant '0x0F' of type 'untyped integer'")
}

@(test)
matrix_nil_base_reports_domain :: proc(t: ^testing.T) {
	diagnostics: select_case
	found, err := check_matrix_nil_base("(nil)", source.Span{1, 2, 7}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot use matrix indexing on '(nil)' of type 'untyped nil'")
}

@(test)
matrix_type_base_reports_not_expression :: proc(t: ^testing.T) {
	diagnostics: select_case
	found, err := check_matrix_type_base("(M)", source.Span{1, 2, 5}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "'(M)' is not an expression but a type")
}

@(test)
matrix_index_invalid_base_has_specific_finding :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	diagnostics: select_case
	_, found, err := check_matrix_index(artifact, Operand{type = integer}, {}, {}, {}, {}, {}, {}, "", "", "m", "int", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot use matrix indexing on 'm' of type 'int'")
}

@(test)
matrix_pointer_index_checks_both_coordinates :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, f32, 2, 2)
	pointer, _ := artifact_pointer(artifact, made)
	diagnostics: select_case
	answer, found, err := check_matrix_index(artifact, Operand{type = pointer}, {}, {}, {}, {}, {}, {}, "nil", "int", "m", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true, true, false, false, true)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, answer.type, f32)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, diagnostics.messages[1].message, "'int' is not an expression but a type, in this context it is ambiguous")
}

@(test)
matrix_index_checks_nil_and_type_independently :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, f32, 2, 2)
	diagnostics: select_case
	answer, found, err := check_matrix_index(artifact, Operand{type = made}, {}, {}, {}, source.Span{1, 2, 5}, source.Span{1, 6, 9}, {}, "nil", "int", "m", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true, true, false, false, true)
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 2)
	testing.expect_value(t, answer.type, f32)
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, diagnostics.messages[1].message, "'int' is not an expression but a type, in this context it is ambiguous")
}

@(test)
matrix_double_index_checks_each_bound :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, f32, 2, 2)
	zero := operator_const(t, artifact, 0, "0")
	one := operator_const(t, artifact, 0, "1")
	nine := operator_const(t, artifact, 0, "9")
	if f32 == 0 || made == 0 || zero == 0 || one == 0 || nine == 0 {
		return
	}
	diagnostics: select_case
	answer, found, answer_error := check_matrix_index(artifact, Operand{type = made}, Operand{constant = zero}, Operand{constant = one}, {}, {}, {}, {}, "0", "1", "m", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true)
	testing.expect_value(t, answer_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, answer.type, f32)
	col_diagnostics: select_case
	_, col_found, col_error := check_matrix_index(artifact, Operand{type = made}, Operand{constant = zero}, Operand{constant = nine}, {}, {}, {}, {}, "0", "9", "m", "", select_description(), scratch, col_diagnostics.messages[:], col_diagnostics.labels[:], col_diagnostics.text[:], true)
	testing.expect_value(t, col_error, Error.None)
	testing.expect_value(t, col_found, 1)
	testing.expect_value(t, col_diagnostics.messages[0].code, "SEM012")
	testing.expect_value(t, col_diagnostics.messages[0].message, "Index '9' is out of bounds range 0..<2, got 9")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
matrix_slices_report_the_matrix_domain :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	f32, _ := artifact_float(artifact, 32)
	made, _ := artifact_matrix(artifact, f32, 2, 2)
	zero := operator_const(t, artifact, 0, "0")
	one := operator_const(t, artifact, 0, "1")
	if f32 == 0 || made == 0 || zero == 0 || one == 0 {
		return
	}
	diagnostics: select_case
	_, found, slice_error := check_slice(artifact, Operand{type = made}, Operand{constant = zero}, Operand{constant = one}, {}, {}, {}, {}, "0", "1", "m", "", select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], true)
	testing.expect_value(t, slice_error, Error.None)
	testing.expect_value(t, found, 1)
	testing.expect_value(t, diagnostics.messages[0].code, "SEM012")
	testing.expect_value(t, diagnostics.messages[0].message, "Cannot slice 'm' of type 'matrix[2, 2]f32'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}

@(test)
assertions_check_variants_and_bases :: proc(t: ^testing.T) {
	scratch := context.allocator
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	signed := operator_int(t, artifact, true, 0)
	boolean := operator_bool(t, artifact)
	f32, _ := artifact_float(artifact, 32)
	_ = boolean
	string_type, _ := artifact_type(artifact, .String)
	union_type := select_union_fixture(t, artifact, []Type_ID{signed, string_type})
	single := select_union_fixture(t, artifact, []Type_ID{f32})
	if signed == 0 || f32 == 0 || string_type == 0 || union_type == 0 || single == 0 {
		return
	}
	diagnostics: select_case
	answer, found, answer_error := check_assert_typed(artifact, Operand{type = union_type}, "u", signed, "int", {}, select_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
	testing.expect_value(t, answer_error, Error.None)
	testing.expect_value(t, found, 0)
	testing.expect_value(t, answer.type, signed)
	mismatch_diagnostics: select_case
	_, mismatch_found, mismatch_error := check_assert_typed(artifact, Operand{type = union_type}, "u", f32, "f32", {}, select_description(), scratch, mismatch_diagnostics.messages[:], mismatch_diagnostics.labels[:], mismatch_diagnostics.text[:])
	testing.expect_value(t, mismatch_error, Error.None)
	testing.expect_value(t, mismatch_found, 1)
	testing.expect_value(t, mismatch_diagnostics.messages[0].code, "SEM036")
	testing.expect_value(t, mismatch_diagnostics.messages[0].message, "Cannot type assert 'u' to 'f32' as it is not a variant of that union")
	domain_diagnostics: select_case
	_, domain_found, domain_error := check_assert_typed(artifact, Operand{type = signed}, "i", signed, "int", {}, select_description(), scratch, domain_diagnostics.messages[:], domain_diagnostics.labels[:], domain_diagnostics.text[:])
	testing.expect_value(t, domain_error, Error.None)
	testing.expect_value(t, domain_found, 1)
	testing.expect_value(t, domain_diagnostics.messages[0].code, "SEM036")
	testing.expect_value(t, domain_diagnostics.messages[0].message, "Type assertions can only operate on unions and 'any', got int")
	inferred_diagnostics: select_case
	inferred, inferred_found, inferred_error := check_assert_inferred(artifact, Operand{type = single}, "u", {}, select_description(), scratch, inferred_diagnostics.messages[:], inferred_diagnostics.labels[:], inferred_diagnostics.text[:])
	testing.expect_value(t, inferred_error, Error.None)
	testing.expect_value(t, inferred_found, 0)
	testing.expect_value(t, inferred.type, f32)
	count_diagnostics: select_case
	_, count_found, count_error := check_assert_inferred(artifact, Operand{type = union_type}, "u", {}, select_description(), scratch, count_diagnostics.messages[:], count_diagnostics.labels[:], count_diagnostics.text[:])
	testing.expect_value(t, count_error, Error.None)
	testing.expect_value(t, count_found, 1)
	testing.expect_value(t, count_diagnostics.messages[0].code, "SEM036")
	testing.expect_value(t, count_diagnostics.messages[0].message, "Type assertions with .? can only operate on unions with 1 variant, got 2")
	nil_diagnostics: select_case
	nil_found, nil_error := check_assert_nil("nil", {}, nil_diagnostics.messages[:], nil_diagnostics.labels[:], nil_diagnostics.text[:])
	testing.expect_value(t, nil_error, Error.None)
	testing.expect_value(t, nil_found, 1)
	testing.expect_value(t, nil_diagnostics.messages[0].code, "SEM036")
	testing.expect_value(t, nil_diagnostics.messages[0].message, "A type assertion cannot be applied to an untyped expression: 'nil'")
	testing.expect_value(t, publish_artifact(artifact), Error.None)
}
