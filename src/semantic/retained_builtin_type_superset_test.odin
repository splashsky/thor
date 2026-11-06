package semantic

import "../target"
import "core:testing"

@(private="package", require_results)
retained_superset_test_enum :: proc(artifact: Artifact, base: Type_ID, names, values: []string) -> (Type_ID, Error) {
	if len(names) != len(values) {return 0, .Invalid_Value}
	scope, scope_error := artifact_scope(artifact, 0, .Block)
	if scope_error != .None {return 0, scope_error}
	type, type_error := retained_enum_type(artifact, scope, base, target.windows_amd64())
	if type_error != .None {return 0, type_error}
	for name, index in names {
		_, add_error := retained_enum_add(artifact, type, 0, name, exact_test_int(values[index]), false, {}, target.windows_amd64(), context.allocator)
		if add_error != .None {return 0, add_error}
	}
	if finish_error := retained_enum_finish(artifact, type); finish_error != .None {return 0, finish_error}
	return type, .None
}

// Reference: m3fmt_type_superset and its wrapped and invalid forms.
@(test)
retained_builtin_type_superset_checks_enum_and_union_members :: proc(t: ^testing.T) {
	for example in ([?]struct {name: string, answer, uncovered: bool}{
		{"enum_subset", true, false}, {"enum_reverse", false, false},
		{"enum_value", false, false}, {"enum_base", false, false},
		{"enum_blank", false, true}, {"blank_structural", false, true}, {"same_basic", true, false},
		{"union_prefix", true, false}, {"union_reverse", false, false},
		{"union_order", false, false}, {"union_policy", false, false},
		{"different_kind", false, true},
	}) {
		fixture: Retained_Builtin_Test
		if !retained_builtin_simd_test_make(t, &fixture, 1) {
			retained_builtin_test_destroy(&fixture)
			return
		}
		defer retained_builtin_test_destroy(&fixture)
		data := (^Retained_Checker_Data)(fixture.checker)
		integer, _ := retained_typed_basic(fixture.artifact, .Int)
		small, _ := retained_typed_basic(fixture.artifact, .U8)
		string_type, _ := retained_typed_basic(fixture.artifact, .String)
		boolean, _ := retained_typed_basic(fixture.artifact, .Bool)
		names := [?]string{"A", "B", "C"}
		values := [?]string{"1", "2", "4"}
		one_name := [?]string{"A"}
		one_value := [?]string{"1"}
		superset, super_error := retained_superset_test_enum(fixture.artifact, integer, names[:], values[:])
		subset, sub_error := retained_superset_test_enum(fixture.artifact, integer, one_name[:], one_value[:])
		if !testing.expect_value(t, super_error, Error.None) || !testing.expect_value(t, sub_error, Error.None) {return}
		switch example.name {
		case "enum_reverse":
			superset, subset = subset, superset
		case "enum_value":
			wrong := [?]string{"2"}
			subset, sub_error = retained_superset_test_enum(fixture.artifact, integer, one_name[:], wrong[:])
		case "enum_base":
			subset, sub_error = retained_superset_test_enum(fixture.artifact, small, one_name[:], one_value[:])
		case "enum_blank":
			blank_names := [?]string{"A", "_"}
			blank_values := [?]string{"1", "2"}
			subset, sub_error = retained_superset_test_enum(fixture.artifact, integer, blank_names[:], blank_values[:])
		case "blank_structural":
			first_names := [?]string{"A", "_"}
			first_values := [?]string{"1", "0"}
			second_names := [?]string{"A", "_", "_"}
			second_values := [?]string{"1", "0", "0"}
			superset, super_error = retained_superset_test_enum(fixture.artifact, integer, first_names[:], first_values[:])
			subset, sub_error = retained_superset_test_enum(fixture.artifact, integer, second_names[:], second_values[:])
		case "same_basic":
			superset, subset = integer, integer
		case "union_prefix", "union_reverse", "union_order", "union_policy":
			all := [?]Type_ID{integer, string_type, boolean}
			prefix := [?]Type_ID{integer, string_type}
			reordered := [?]Type_ID{string_type, integer}
			superset, super_error = retained_test_union(fixture.artifact, all[:])
			if example.name == "union_order" {
				subset, sub_error = retained_test_union(fixture.artifact, reordered[:])
			} else if example.name == "union_policy" {
				subset, sub_error = retained_test_union(fixture.artifact, prefix[:], .No_Nil)
			} else {
				subset, sub_error = retained_test_union(fixture.artifact, prefix[:])
			}
			if example.name == "union_reverse" {superset, subset = subset, superset}
		case "different_kind":
			variants := [?]Type_ID{integer, string_type}
			subset, sub_error = retained_test_union(fixture.artifact, variants[:])
		}
		if !testing.expect_value(t, super_error, Error.None) || !testing.expect_value(t, sub_error, Error.None) {return}
		_, left_error := retained_universe_add(data, "x", .Type_Name, {mode = .Type, type = superset})
		_, right_error := retained_universe_add(data, "y", .Type_Name, {mode = .Type, type = subset})
		if !testing.expect_value(t, left_error, Error.None) || !testing.expect_value(t, right_error, Error.None) {return}
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		value, error := check_retained_builtin(
			retained_builtin_test_input(&fixture), Builtin_ID(Builtin_Kind.Intrinsic_Type_Is_Superset_Of), &report,
		)
		if example.uncovered {
			testing.expect_value(t, error, Error.Uncovered_Construct)
			continue
		}
		if !testing.expect_value(t, error, Error.None) {continue}
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		if testing.expect(t, value.exact != 0) {
			exact := data.values[int(value.exact) - 1].value
			testing.expect_value(t, exact.kind, Exact_Kind.Bool)
			testing.expect_value(t, exact.boolean, example.answer)
		}
	}
}
