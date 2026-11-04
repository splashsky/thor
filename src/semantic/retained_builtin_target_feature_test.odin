package semantic

import "../diagnostic"
import "../source"
import "../syntax"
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

// Reference: m3builtin_target_feature_invalid and its wrapped variant.
@(test)
retained_builtin_target_feature_diagnoses_invalid_names_and_recovers :: proc(t: ^testing.T) {
	for example in ([?]struct {features, message: string, enabled, wrapped: bool}{
		{"sse2,+not-a-target-feature", "Target feature '+not-a-target-feature' is not a valid target feature", false, false},
		{"-not-a-target-feature", "Target feature '-not-a-target-feature' is not a valid target feature", true, true},
	}) {
		f: Retained_Builtin_Test
		if !retained_builtin_expand_test_make(t, &f) {retained_builtin_test_destroy(&f); return}
		if example.wrapped {
			syntax.destroy_tree(&f.tree)
			source.destroy_snapshot(&f.snapshot)
			snapshot, snapshot_error := source.create_snapshot(1, "input", "L((x))", context.allocator)
			if !testing.expect_value(t, snapshot_error, source.Error.None) {retained_builtin_test_destroy(&f); return}
			f.snapshot = snapshot
			tokens := [?]syntax.Token{
				{kind = .Identifier, span = {1, 0, 1}}, {kind = .Open_Paren, span = {1, 1, 2}, origin = 1},
				{kind = .Open_Paren, span = {1, 2, 3}, origin = 2}, {kind = .Identifier, span = {1, 3, 4}, origin = 3},
				{kind = .Close_Paren, span = {1, 4, 5}, origin = 4}, {kind = .Close_Paren, span = {1, 5, 6}, origin = 5},
				{kind = .EOF, span = {1, 6, 6}, origin = 6},
			}
			nodes := [?]syntax.Node{
				{kind = .File, span = {1, 0, 6}, tokens = {0, 7}},
				{kind = .Call_Expression, parent = 1, span = {1, 0, 6}, tokens = {0, 6}},
				{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
				{kind = .Argument_List, parent = 2, span = {1, 1, 6}, tokens = {1, 6}},
				{kind = .Parenthesized_Expression, parent = 4, span = {1, 2, 5}, tokens = {2, 5}},
				{kind = .Identifier_Expression, parent = 5, span = {1, 3, 4}, tokens = {3, 4}},
			}
			tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
			if !testing.expect_value(t, tree_error, syntax.Error.None) {retained_builtin_test_destroy(&f); return}
			f.tree = tree
		}
		data := (^Retained_Checker_Data)(f.checker)
		type, _ := retained_untyped_basic(f.artifact, .String)
		exact, _ := retained_store_exact(data, 0, exact_string(example.features))
		_, _ = retained_universe_add(data, "x", .Constant, {mode = .Constant, type = type, exact = exact})
		input := retained_builtin_test_input(&f)
		messages: [1]diagnostic.Message
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:]}
		input.diagnostics = &sink
		entries: [1]Builtin_Uncovered
		report := Uncovered_Report{builtins = entries[:]}
		_, unknown_error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
		testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
		testing.expect_value(t, sink.message_count, 0)
		input.default_target_features = true
		report = Uncovered_Report{builtins = entries[:]}
		result, error := check_retained_builtin(input, Builtin_ID(Builtin_Kind.Intrinsic_Has_Target_Feature), &report)
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, sink.message_count, 1)
		testing.expect_value(t, messages[0].message, example.message)
		argument, _ := syntax.node(f.tree, 5)
		testing.expect_value(t, messages[0].primary, argument.span)
		testing.expect_value(t, result.mode, Addressing_Mode.Constant)
		if testing.expect(t, result.exact != 0) {
			testing.expect_value(t, data.values[int(result.exact) - 1].value.boolean, example.enabled)
		}
		retained_builtin_test_destroy(&f)
	}
}
