package semantic

import "../target"
import "core:mem"
import "core:testing"

@(test)
retained_type_diagnostic_spellings :: proc(t: ^testing.T) {
	storage: [4096]u8
	arena: mem.Arena
	mem.arena_init(&arena, storage[:])
	scratch := mem.arena_allocator(&arena)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	description := target.windows_amd64()
	integer, _ := retained_typed_basic(artifact, .Int)
	floating, _ := retained_typed_basic(artifact, .F32)
	byte, _ := retained_typed_basic(artifact, .Byte)
	rune_type, _ := retained_typed_basic(artifact, .Rune)
	dynamic_array, _ := retained_dynamic_array(artifact, integer)
	fixed, _ := retained_fixed_dynamic_array(artifact, integer, 4)
	vector, _ := retained_simd_type(artifact, floating, 4)
	matrix_type, _ := retained_matrix_type(artifact, floating, 2, 3, true)
	scope, _ := artifact_scope(artifact, 0, .Package)
	members, _ := artifact_scope(artifact, 0, .Block)
	enum_type, _ := retained_enum_type(artifact, members, integer, description)
	_, _ = retained_enum_add(artifact, enum_type, 0, "A", exact_test_int("0"), false, {}, description, context.allocator)
	_, _ = retained_enum_add(artifact, enum_type, 0, "B", exact_test_int("1"), false, {}, description, context.allocator)
	testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
	named, _ := artifact_distinct(artifact, enum_type)
	_, _ = artifact_symbol(artifact, "Index", scope, .Type_Name, named, false, {})
	array, _ := retained_enumerated_array(artifact, integer, named, context.allocator)
	sparse, _ := retained_enumerated_array(artifact, integer, named, context.allocator, true)
	params, _ := artifact_scope(artifact, 0, .Block)
	results, _ := artifact_scope(artifact, 0, .Block)
	argument, _ := artifact_slice(artifact, integer)
	testing.expect_value(t, retained_proc_add(artifact, params, results, false, "items", argument, {}), Error.None)
	variadic, _ := retained_proc_type(artifact, params, results, "", 0)
	c_params, _ := artifact_scope(artifact, 0, .Block)
	c_results, _ := artifact_scope(artifact, 0, .Block)
	any_type, _ := retained_typed_basic(artifact, .Any)
	c_argument, _ := artifact_slice(artifact, any_type)
	testing.expect_value(t, retained_proc_add(artifact, c_params, c_results, false, "items", c_argument, {}), Error.None)
	c_variadic, _ := retained_proc_type(artifact, c_params, c_results, "c", 0, true)
	record_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", record_members, .Variable, floating, false, {})
	record, _ := retained_struct_type(artifact, record_members)
	named_record, _ := artifact_distinct(artifact, record)
	_, _ = artifact_symbol(artifact, "Record", scope, .Type_Name, named_record, false, {})
	soa_fixed, _ := retained_soa_type(artifact, named_record, 4, false, context.allocator)
	soa_slice, _ := retained_soa_type(artifact, named_record, 0, true, context.allocator)
	soa_dynamic, _ := retained_soa_type(artifact, named_record, 0, false, context.allocator, true, integer)
	soa_pointer, _ := retained_soa_pointer(artifact, soa_fixed)
	u16_type, _ := retained_typed_basic(artifact, .U16)
	u8_type, _ := retained_typed_basic(artifact, .U8)
	bool_type, _ := retained_typed_basic(artifact, .Bool)
	bit_fields := [?]Retained_Bit_Field{{"a", u8_type, 3, {}}, {"_", u8_type, 2, {}}, {"b", bool_type, 1, {}}}
	bit_field_type, bit_field_error := retained_bit_field_type(artifact, u16_type, bit_fields[:], description)
	testing.expect_value(t, bit_field_error, Error.None)
	negative_set, _ := retained_range_bit_set(artifact, integer, 0, -3, 4, description)
	rune_set, _ := retained_range_bit_set(artifact, rune_type, u16_type, 65, 72, description)
	minimum_set, _ := retained_range_bit_set(artifact, integer, 0, min(i64), min(i64) + 1, description)
	enum_set, _ := retained_enum_bit_set(artifact, named, 0, description, context.allocator)
	anonymous_enum_set, _ := retained_enum_bit_set(artifact, enum_type, 0, description, context.allocator)
	for example in ([?]struct {id: Type_ID, spelling: string}{
		{integer, "int"}, {rune_type, "rune"}, {byte, "u8"},
		{dynamic_array, "[dynamic]int"}, {fixed, "[dynamic; 4]int"},
		{vector, "#simd[4]f32"}, {matrix_type, "#row_major matrix[2, 3]f32"},
		{array, "[Index]int"}, {sparse, "#sparse[Index]int"},
		{variadic, "proc(..int)"}, {c_variadic, "proc \"cdecl\" (#c_vararg ..any)"},
		{soa_fixed, "#soa[4]Record"}, {soa_slice, "#soa[]Record"},
		{soa_dynamic, "#soa[dynamic]Record"}, {soa_pointer, "#soa ^#soa[4]Record"},
		{bit_field_type, "bit_field u16 {a: u8 | 3, _: u8 | 2, b: bool | 1 }"},
		{enum_type, "enum int {A, B}"},
		{negative_set, "bit_set[-3..=4]"}, {rune_set, "bit_set[65..=72; u16]"},
		{minimum_set, "bit_set[-9223372036854775808..=-9223372036854775807]"},
		{enum_set, "bit_set[Index]"}, {anonymous_enum_set, "bit_set[enum int {A, B}]"},
	}) {
		spelling, ok := render_member_type(artifact, example.id, description, scratch)
		testing.expect(t, ok)
		testing.expect_value(t, spelling, example.spelling)
	}

	// Reference: m3_type_render_long_procedure.
	@(test)
	retained_type_long_procedure_diagnostic_spelling :: proc(t: ^testing.T) {
		storage: [8192]u8
		arena: mem.Arena
		mem.arena_init(&arena, storage[:])
		scratch := mem.arena_allocator(&arena)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		integer, integer_error := retained_typed_basic(artifact, .Int)
		if !testing.expect_value(t, integer_error, Error.None) {return}
		elements :: "int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int, int"
		for results in ([?]bool{false, true}) {
			params, _ := artifact_scope(artifact, 0, .Block)
			result_scope, _ := artifact_scope(artifact, 0, .Block)
			for _ in 0..<33 {
				add_error := retained_proc_add(artifact, params, result_scope, results, "", integer, {})
				if !testing.expect_value(t, add_error, Error.None) {return}
			}

			// Reference: m3_type_render_long_union.
			@(test)
			retained_type_long_union_diagnostic_spelling :: proc(t: ^testing.T) {
				storage: [8192]u8
				arena: mem.Arena
				mem.arena_init(&arena, storage[:])
				scratch := mem.arena_allocator(&arena)
				artifact, artifact_error := create_artifact(context.allocator)
				if !testing.expect_value(t, artifact_error, Error.None) {return}
				defer destroy_artifact(&artifact)
				integer, integer_error := retained_typed_basic(artifact, .Int)
				if !testing.expect_value(t, integer_error, Error.None) {return}
				members, _ := artifact_scope(artifact, 0, .Block)
				for count in 1..=33 {
					array, array_error := artifact_array(artifact, integer, u64(count))
					if !testing.expect_value(t, array_error, Error.None) {return}
					if !testing.expect_value(t, retained_union_add(artifact, members, array, {}), Error.None) {return}
				}

				// Reference: m3_type_render_long_group.
				@(test)
				retained_type_long_group_signature_spelling :: proc(t: ^testing.T) {
					storage: [8192]u8
					arena: mem.Arena
					mem.arena_init(&arena, storage[:])
					scratch := mem.arena_allocator(&arena)
					artifact, artifact_error := create_artifact(context.allocator)
					if !testing.expect_value(t, artifact_error, Error.None) {return}
					defer destroy_artifact(&artifact)
					integer, integer_error := retained_typed_basic(artifact, .Int)
					if !testing.expect_value(t, integer_error, Error.None) {return}
					params, _ := artifact_scope(artifact, 0, .Block)
					results, _ := artifact_scope(artifact, 0, .Block)
					for i in 0..<33 {
						name := [3]u8{'a', u8('0' + i / 10), u8('0' + i % 10)}
						if !testing.expect_value(t, retained_proc_add(artifact, params, results, false, string(name[:]), integer, {}), Error.None) {return}
					}

					// Reference: m3_type_render_deep_arrays.
					@(test)
					retained_type_deep_constructor_spelling :: proc(t: ^testing.T) {
						storage: [8192]u8
						arena: mem.Arena
						mem.arena_init(&arena, storage[:])
						scratch := mem.arena_allocator(&arena)
						artifact, artifact_error := create_artifact(context.allocator)
						if !testing.expect_value(t, artifact_error, Error.None) {return}
						defer destroy_artifact(&artifact)
						floating, _ := retained_typed_basic(artifact, .F32)
						type, vector_error := retained_simd_type(artifact, floating, 4)
						if !testing.expect_value(t, vector_error, Error.None) {return}
						for _ in 0..<40 {
							next, array_error := artifact_array(artifact, type, 1)
							if !testing.expect_value(t, array_error, Error.None) {return}
							type = next
						}

						// Reference: m3_type_render_deep_indexed.
						@(test)
						retained_type_deep_indexed_spelling :: proc(t: ^testing.T) {
							storage: [16384]u8
							arena: mem.Arena
							mem.arena_init(&arena, storage[:])
							scratch := mem.arena_allocator(&arena)
							artifact, artifact_error := create_artifact(context.allocator)
							if !testing.expect_value(t, artifact_error, Error.None) {return}
							defer destroy_artifact(&artifact)
							description := target.windows_amd64()
							integer, _ := retained_typed_basic(artifact, .Int)
							members, _ := artifact_scope(artifact, 0, .Block)
							enum_type, _ := retained_enum_type(artifact, members, integer, description)
							_, enum_error := retained_enum_add(artifact, enum_type, 0, "One", exact_test_int("0"), false, {}, description, context.allocator)
							if !testing.expect_value(t, enum_error, Error.None) {return}
							testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
							index, _ := artifact_distinct(artifact, enum_type)
							names, _ := artifact_scope(artifact, 0, .Package)
							_, _ = artifact_symbol(artifact, "Index", names, .Type_Name, index, false, {})
							array, map_type := integer, integer
							for _ in 0..<40 {
								next_array, array_error := retained_enumerated_array(artifact, array, index, context.allocator)
								if !testing.expect_value(t, array_error, Error.None) {return}
								array = next_array
								next_map, map_error := artifact_map(artifact, integer, map_type)
								if !testing.expect_value(t, map_error, Error.None) {return}
								map_type = next_map
							}
							rendered_array, array_ok := render_member_type(artifact, array, description, scratch)
							testing.expect(t, array_ok)
							testing.expect_value(t, rendered_array, "[Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index][Index]int")
							rendered_map, map_ok := render_member_type(artifact, map_type, description, scratch)
							testing.expect(t, map_ok)
							testing.expect_value(t, rendered_map, "map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]map[int]int")
							data := (^Artifact_Data)(artifact)
							data.types[int(map_type) - 1].elem_a = map_type
							_, invalid_map_ok := render_member_type(artifact, map_type, description, scratch)
							testing.expect(t, !invalid_map_ok)
							data.types[int(map_type) - 1].elem_a = integer
							data.types[int(array) - 1].elem_b = array
							_, invalid_array_ok := render_member_type(artifact, array, description, scratch)
							testing.expect(t, !invalid_array_ok)
							data.types[int(array) - 1].elem_b = index
						}
						expected :: "[1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1][1]#simd[4]f32"
						rendered, ok := render_member_type(artifact, type, target.windows_amd64(), scratch)
						testing.expect(t, ok)
						testing.expect_value(t, rendered, expected)
						pointer, _ := artifact_pointer(artifact, type)
						slice, _ := artifact_slice(artifact, pointer)
						mixed, mixed_ok := render_member_type(artifact, slice, target.windows_amd64(), scratch)
						testing.expect(t, mixed_ok)
						testing.expect_value(t, mixed, "[]^" + expected)
						data := (^Artifact_Data)(artifact)
						original_element := data.types[int(type) - 1].elem_a
						data.types[int(type) - 1].elem_a = type
						_, invalid_ok := render_member_type(artifact, slice, target.windows_amd64(), scratch)
						testing.expect(t, !invalid_ok)
						data.types[int(type) - 1].elem_a = original_element
					}
					procedure, procedure_error := retained_proc_type(artifact, params, results, "")
					if !testing.expect_value(t, procedure_error, Error.None) {return}
					rendered, ok := render_group_signature(artifact, procedure, target.windows_amd64(), scratch)
					testing.expect(t, ok)
					testing.expect_value(t, rendered, "proc(a00: int, a01: int, a02: int, a03: int, a04: int, a05: int, a06: int, a07: int, a08: int, a09: int, a10: int, a11: int, a12: int, a13: int, a14: int, a15: int, a16: int, a17: int, a18: int, a19: int, a20: int, a21: int, a22: int, a23: int, a24: int, a25: int, a26: int, a27: int, a28: int, a29: int, a30: int, a31: int, a32: int)")
					result_params, _ := artifact_scope(artifact, 0, .Block)
					result_scope, _ := artifact_scope(artifact, 0, .Block)
					boolean, _ := retained_typed_basic(artifact, .Bool)
					testing.expect_value(t, retained_proc_add(artifact, result_params, result_scope, false, "x", boolean, {}), Error.None)
					for i in 0..<33 {
						name := [3]u8{'r', u8('0' + i / 10), u8('0' + i % 10)}
						if !testing.expect_value(t, retained_proc_add(artifact, result_params, result_scope, true, string(name[:]), integer, {}), Error.None) {return}
					}
					result_procedure, result_error := retained_proc_type(artifact, result_params, result_scope, "")
					if !testing.expect_value(t, result_error, Error.None) {return}
					rendered_results, results_ok := render_group_signature(artifact, result_procedure, target.windows_amd64(), scratch)
					testing.expect(t, results_ok)
					testing.expect_value(t, rendered_results, "proc(x: bool) -> (r00: int, r01: int, r02: int, r03: int, r04: int, r05: int, r06: int, r07: int, r08: int, r09: int, r10: int, r11: int, r12: int, r13: int, r14: int, r15: int, r16: int, r17: int, r18: int, r19: int, r20: int, r21: int, r22: int, r23: int, r24: int, r25: int, r26: int, r27: int, r28: int, r29: int, r30: int, r31: int, r32: int)")
				}
				union_type, union_error := retained_union_type(artifact, members)
				if !testing.expect_value(t, union_error, Error.None) {return}
				rendered, ok := render_member_type(artifact, union_type, target.windows_amd64(), scratch)
				testing.expect(t, ok)
				testing.expect_value(t, rendered, "union {[1]int, [2]int, [3]int, [4]int, [5]int, [6]int, [7]int, [8]int, [9]int, [10]int, [11]int, [12]int, [13]int, [14]int, [15]int, [16]int, [17]int, [18]int, [19]int, [20]int, [21]int, [22]int, [23]int, [24]int, [25]int, [26]int, [27]int, [28]int, [29]int, [30]int, [31]int, [32]int, [33]int}")
			}
			procedure, procedure_error := retained_proc_type(artifact, params, result_scope, "")
			if !testing.expect_value(t, procedure_error, Error.None) {return}
			rendered, ok := render_member_type(artifact, procedure, target.windows_amd64(), scratch)
			testing.expect(t, ok)
			if results {
				testing.expect_value(t, rendered, "proc() -> (" + elements + ")")
			} else {
				testing.expect_value(t, rendered, "proc(" + elements + ")")
			}
		}
	}
	data := (^Artifact_Data)(artifact)
	data.types[int(negative_set) - 1].elem_b = negative_set
	_, recursive_ok := render_member_type(artifact, negative_set, description, scratch)
	testing.expect(t, !recursive_ok)
	data.types[int(negative_set) - 1].elem_b = 0
	packed_members, _ := artifact_scope(artifact, 0, .Block)
	_, _ = artifact_symbol(artifact, "x", packed_members, .Variable, integer, false, {})
	packed, _ := retained_struct_type(artifact, packed_members, true)
	flagged, _ := retained_struct_type(artifact, packed_members, packed = true, all_or_none = true, simple = true)
	tagged_members, _ := artifact_scope(artifact, 0, .Block)
	tagged_field, _ := artifact_symbol(artifact, "x", tagged_members, .Variable, integer, false, {})
	testing.expect_value(t, retained_field_tag_set(artifact, tagged_field, "tag"), Error.None)
	tagged, _ := retained_struct_type(artifact, tagged_members)
	union_members, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_union_add(artifact, union_members, integer, {}), Error.None)
	testing.expect_value(t, retained_union_add(artifact, union_members, rune_type, {}), Error.None)
	no_nil, _ := retained_union_type(artifact, union_members, .No_Nil)
	aligned_members, _ := artifact_scope(artifact, 0, .Block)
	testing.expect_value(t, retained_union_add(artifact, aligned_members, integer, {}), Error.None)
	testing.expect_value(t, retained_union_add(artifact, aligned_members, rune_type, {}), Error.None)
	aligned, _ := retained_union_type(artifact, aligned_members, .No_Nil, 16, description)
	short_members, _ := artifact_scope(artifact, 0, .Block)
	for i in 0..<16 {
		name := [3]u8{'f', u8('0' + i / 10), u8('0' + i % 10)}
		_, _ = artifact_symbol(artifact, string(name[:]), short_members, .Variable, integer, false, {})
	}
	short, _ := retained_struct_type(artifact, short_members)
	many_members, _ := artifact_scope(artifact, 0, .Block)
	for _ in 0..<17 {
		_, _ = artifact_symbol(artifact, "_", many_members, .Variable, integer, false, {})
	}
	many, _ := retained_struct_type(artifact, many_members)
	many_packed, _ := retained_struct_type(artifact, many_members, packed = true)
	for example in ([?]struct {id: Type_ID, spelling: string}{
		{packed, "struct #packed {x: int}"},
		{flagged, "struct #packed #all_or_none #simple {x: int}"}, {tagged, "struct {x: int}"},
		{no_nil, "union #no_nil {int, rune}"}, {aligned, "union #no_nil #align 16 {int, rune}"},
		{short, "struct {f00: int, f01: int, f02: int, f03: int, f04: int, f05: int, f06: int, f07: int, f08: int, f09: int, f10: int, f11: int, f12: int, f13: int, f14: int, f15: int}"},
		{many, "struct {17 fields...}"}, {many_packed, "struct #packed {17 fields...}"},
	}) {
		spelling, ok := render_member_type(artifact, example.id, description, scratch)
		testing.expect(t, ok)
		testing.expect_value(t, spelling, example.spelling)
	}
}
