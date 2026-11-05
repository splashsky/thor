package semantic

import "core:testing"

// Reference: m3runtime_map_cell_info and m3runtime_map_cell_info_wrapped.
@(test)
retained_builtin_map_cell_info_resolves_runtime_pointer :: proc(t: ^testing.T) {
	f: Retained_Builtin_Test
	defer retained_builtin_test_destroy(&f)
	if !retained_builtin_expand_test_make(t, &f) {return}
	data := (^Retained_Checker_Data)(f.checker)
	element, _ := retained_typed_basic(f.artifact, .U64)
	_, _ = retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = element})
	runtime, _ := artifact_scope(f.artifact, 0, .Package)
	members, _ := artifact_scope(f.artifact, 0, .Block)
	cell, _ := retained_struct_type(f.artifact, members)
	_, _ = artifact_symbol(f.artifact, "Map_Cell_Info", runtime, .Type_Name, cell, false, {})
	input := retained_builtin_test_input(&f)
	input.runtime_scope = runtime
	entries: [1]Builtin_Uncovered
	report := Uncovered_Report{builtins = entries[:]}
	result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Map_Cell_Info), &report)
	if !testing.expect_value(t, error, Error.None) {return}
	testing.expect_value(t, result.mode, Addressing_Mode.Value)
	pointer, pointer_error := type_info(f.artifact, result.type)
	testing.expect_value(t, pointer_error, Error.None)
	testing.expect_value(t, pointer.kind, Type_Kind.Pointer)
	testing.expect_value(t, pointer.elem_a, cell)
	input.runtime_scope = 0
	_, missing_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Type_Map_Cell_Info), &report)
	testing.expect_value(t, missing_error, Error.Uncovered_Construct)
}
