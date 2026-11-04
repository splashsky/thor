package semantic

import "core:testing"

// Reference: m3builtin_target_features_default and m3_target_feature_invalid.
@(test)
retained_builtin_target_feature_checks_known_defaults :: proc(t: ^testing.T) {
	for example in ([?]struct {features: string, known, valid, enabled: bool}{
		{"sse2", true, true, true},
		{"avx", true, true, false},
		{"+sse2,-avx", true, true, true},
		{"avx,sse2", true, true, false},
		{"-sse2", true, true, false},
		{"", true, true, true},
		{"not-a-target-feature", true, false, false},
		{"sse2", false, false, false},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string(example.features))
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		input := retained_builtin_test_input(&f)
		input.target_features_proven = example.known
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
		if example.valid {
			if testing.expect_value(t, error, Error.None) {
				testing.expect_value(t, result.mode, Addressing_Mode.Constant)
				basic, basic_error := retained_basic_info(f.artifact, result.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
				if testing.expect(t, result.exact != 0) {
					testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.enabled)
				}

				// Reference: m3compose_target_feature_overrides.
				@(test)
				retained_builtin_target_feature_checks_selected_overrides :: proc(t: ^testing.T) {
					for example in ([?]struct {features: string, enabled: bool}{
						{"-sse2", true}, {"sse2", false}, {"avx", true}, {"-avx", false},
					}) {
						f: Retained_Builtin_Test
						if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
						data := (^Retained_Checker_Data)(f.checker)
						type, _ := retained_untyped_basic(f.artifact, .String)
						exact, _ := retained_store_exact(data, 0, exact_string(example.features))
						_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
						input := retained_builtin_test_input(&f)
						input.description.feature_overrides = "-sse2,+avx,-avx,+avx"
						input.target_features_proven = true
						entries: [1]Builtin_Uncovered
						report := Uncovered_Report{builtins = entries[:]}
						result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
						if testing.expect_value(t, error, Error.None) && testing.expect(t, result.exact != 0) {
							testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.enabled)
						}
						retained_builtin_test_destroy(&f)
					}
				}
			}
		} else {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		}
		retained_builtin_test_destroy(&f)
	}
}
