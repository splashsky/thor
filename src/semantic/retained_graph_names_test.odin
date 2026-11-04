package semantic

import "core:testing"

@(private="package")
retained_names_compare :: proc(t: ^testing.T, index: ^Retained_Name_Index, artifact: Artifact, want: int) {
	expected, actual: lookup_case
	expected_count, expected_error := validate_names(artifact, expected.messages[:], expected.labels[:], expected.text[:])
	actual_count, actual_error := retained_name_index_validate(index, artifact, actual.messages[:], actual.labels[:], actual.text[:])
	testing.expect_value(t, expected_error, actual_error)
	testing.expect_value(t, expected_count, actual_count)
	testing.expect_value(t, actual_count, want)
	if actual_count != expected_count {return}
	for message, i in actual.messages[:actual_count] {
		previous := expected.messages[i]
		testing.expect_value(t, message.code, previous.code)
		testing.expect_value(t, message.severity, previous.severity)
		testing.expect_value(t, message.primary, previous.primary)
		testing.expect_value(t, message.message, previous.message)
		testing.expect_value(t, message.help, previous.help)
		testing.expect_value(t, len(message.labels), len(previous.labels))
		if len(message.labels) != len(previous.labels) {continue}
		for label, j in message.labels {
			testing.expect_value(t, label.span, previous.labels[j].span)
			testing.expect_value(t, label.message, previous.labels[j].message)
		}
	}
}

@(test)
retained_names_index_grows_without_losing_names :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope := lookup_scope(t, artifact, 0, .Package)
	index: Retained_Name_Index
	defer retained_name_index_destroy(&index)
	testing.expect_value(t, retained_name_index_init(&index, artifact, context.allocator), Error.None)
	for name in ([?]string{
		"a", "b", "c", "d", "e", "f", "g", "h", "i", "j", "k",
		"l", "m", "n", "o", "p", "q", "r", "s", "t", "u", "v",
	}) {
		_ = lookup_symbol(t, artifact, name, scope, .Constant, 0, false)
	}
	retained_names_compare(t, &index, artifact, 0)
	_ = lookup_symbol(t, artifact, "a", scope, .Constant, 0, false)
	retained_names_compare(t, &index, artifact, 1)
}

@(test)
retained_names_incremental_duplicates_preserve_order :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	first := lookup_scope(t, artifact, 0, .Package)
	second := lookup_scope(t, artifact, 0, .Package)
	_ = lookup_symbol(t, artifact, "first", first, .Constant, 0, false)
	_ = lookup_symbol(t, artifact, "second", second, .Constant, 0, false)
	index: Retained_Name_Index
	defer retained_name_index_destroy(&index)
	testing.expect_value(t, retained_name_index_init(&index, artifact, context.allocator), Error.None)
	_ = lookup_symbol(t, artifact, "new-second", second, .Constant, 0, false)
	_ = lookup_symbol(t, artifact, "new-first", first, .Constant, 0, false)
	retained_names_compare(t, &index, artifact, 0)
	_ = lookup_symbol(t, artifact, "second", second, .Constant, 0, false)
	_ = lookup_symbol(t, artifact, "first", first, .Constant, 0, false)
	retained_names_compare(t, &index, artifact, 2)
}

@(test)
retained_names_incremental_using_target_collision :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	provider := lookup_scope(t, artifact, 0, .Package)
	viewer := lookup_scope(t, artifact, 0, .Package)
	_ = lookup_symbol(t, artifact, "name", viewer, .Constant, 0, false)
	testing.expect_value(t, artifact_using(artifact, viewer, provider, 0, {}), Error.None)
	index: Retained_Name_Index
	defer retained_name_index_destroy(&index)
	testing.expect_value(t, retained_name_index_init(&index, artifact, context.allocator), Error.None)
	_ = lookup_symbol(t, artifact, "name", provider, .Constant, 0, false)
	retained_names_compare(t, &index, artifact, 1)
}

@(test)
retained_names_incremental_existing_import_kind_change :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	scope := lookup_scope(t, artifact, 0, .Package)
	alias := lookup_symbol(t, artifact, "name", scope, .Import_Name, 0, false)
	_ = lookup_symbol(t, artifact, "name", scope, .Constant, 0, false)
	index: Retained_Name_Index
	defer retained_name_index_destroy(&index)
	testing.expect_value(t, retained_name_index_init(&index, artifact, context.allocator), Error.None)
	testing.expect_value(t, artifact_assign_symbol_kind(artifact, alias, .Constant), Error.None)
	retained_names_compare(t, &index, artifact, 1)
}
