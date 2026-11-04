package semantic

import "../target"
import "core:testing"

@(test)
retained_reference_scope_names_match :: proc(t: ^testing.T) {
	universe_names :: #load("testdata/reference_universe_names.txt")
	intrinsic_names :: #load("testdata/reference_intrinsics_names.txt")
	for bedrock in ([2]bool{false, true}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		intrinsics, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}, {
			bedrock_known = true, bedrock = bedrock,
		}), Error.None) {return}
		if !testing.expect_value(t, retained_initialize_intrinsics(checker, intrinsics), Error.None) {return}
		data, data_error := artifact_data(artifact)
		if !testing.expect_value(t, data_error, Error.None) {return}
		for expected_scope in ([2]struct{scope: Scope_ID, names: string}{
			{universe, string(universe_names)}, {intrinsics, string(intrinsic_names)},
		}) {
			expected := make(map[string]bool, context.allocator)
			defer delete(expected)
			for i := 0; i < len(expected_scope.names); {
				if expected_scope.names[i] == ' ' || expected_scope.names[i] == '\r' || expected_scope.names[i] == '\n' {
					i += 1
					continue
				}
				start := i
				for i < len(expected_scope.names) && expected_scope.names[i] != ' ' &&
				    expected_scope.names[i] != '\r' && expected_scope.names[i] != '\n' {i += 1}
				name := expected_scope.names[start:i]
				if bedrock && expected_scope.scope == universe &&
				   (name == "i128" || name == "u128" || name == "i128le" ||
				    name == "u128le" || name == "i128be" || name == "u128be") {continue}
				testing.expectf(t, !expected[name], "duplicate reference name %s", name)
				expected[name] = true
				testing.expectf(t, scope_member(data, expected_scope.scope, name, false) != 0, "missing reference name %s", name)
			}
			actual_count := 0
			for symbol, i in data.symbols {
				if symbol.scope != expected_scope.scope {continue}
				name, name_error := symbol_name(artifact, Symbol_ID(i + 1))
				if !testing.expect_value(t, name_error, Error.None) {return}
				testing.expectf(t, expected[name], "unexpected scope name %s", name)
				actual_count += 1
			}
			testing.expect_value(t, actual_count, len(expected))
		}
	}
}
