package semantic

import "../diagnostic"
import "../source"
import "core:mem"
import "core:testing"

@(private="package")
Retained_Name_Allocation_Limit :: struct {
	backing: mem.Allocator,
	maximum: int,
}

@(private="package")
retained_name_limited_allocator :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	state := (^Retained_Name_Allocation_Limit)(data)
	if (mode == .Alloc || mode == .Alloc_Non_Zeroed) && size > state.maximum {return nil, .Out_Of_Memory}
	return state.backing.procedure(state.backing.data, mode, size, alignment, old_memory, old_size, loc)
}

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
retained_names_initial_index_matches_full_validation :: proc(t: ^testing.T) {
	for scenario in 0..<4 {
		artifact, create_error := create_artifact(context.allocator)
		if !testing.expect_value(t, create_error, Error.None) {return}
		scope := lookup_scope(t, artifact, 0, .Package)
		other := lookup_scope(t, artifact, 0, .Package)
		_ = lookup_symbol(t, artifact, "value", scope, .Constant, 0, false)
		if scenario == 1 {
			_ = lookup_symbol(t, artifact, "value", scope, .Constant, 0, false)
		} else if scenario == 2 {
			_ = lookup_symbol(t, artifact, "value", other, .Constant, 0, false)
			testing.expect_value(t, artifact_using(artifact, scope, other, 0, {}), Error.None)
		} else if scenario == 3 {
			_ = lookup_symbol(t, artifact, "value", scope, .Import_Name, 0, false)
		}
		index: Retained_Name_Index
		testing.expect_value(t, retained_name_index_init(&index, artifact, context.allocator), Error.None)
		expected, actual: lookup_case
		expected_count, expected_error := validate_names(artifact, expected.messages[:], expected.labels[:], expected.text[:])
		actual_count, actual_error := retained_name_index_initial_validate(&index, artifact, actual.messages[:], actual.labels[:], actual.text[:])
		testing.expect_value(t, actual_error, expected_error)
		testing.expect_value(t, actual_count, expected_count)
		for i in 0..<min(actual_count, expected_count) {
			testing.expect_value(t, actual.messages[i].code, expected.messages[i].code)
			testing.expect_value(t, actual.messages[i].primary, expected.messages[i].primary)
			testing.expect_value(t, actual.messages[i].message, expected.messages[i].message)
		}
		retained_name_index_destroy(&index)
		destroy_artifact(&artifact)
	}
}

@(test)
retained_names_lazy_findings_preserve_held_limit :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "a b a b", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope := lookup_scope(t, artifact, 0, .Package)
	for item in ([?]struct {name: string, start: u64}{
		{"a", 0}, {"b", 2}, {"a", 4}, {"b", 6},
	}) {
		_, error := artifact_symbol(artifact, item.name, scope, .Constant, 0, false, {1, item.start, item.start + 1})
		if !testing.expect_value(t, error, Error.None) {return}
	}
	index: Retained_Name_Index
	defer retained_name_index_destroy(&index)
	testing.expect_value(t, retained_name_index_init(&index, artifact, context.allocator), Error.None)
	_, probe_error := retained_name_index_initial_validate(&index, artifact, nil, nil, nil)
	testing.expect_value(t, probe_error, Error.Exhausted)
	storage: lookup_case
	notes: [8]string
	sink := Retained_Diagnostic_Sink{
		messages = storage.messages[:], labels = storage.labels[:], text = storage.text[:],
		notes = notes[:], error_limit = 1,
	}
	files := [?]Retained_Declaration_File{{file = 1, snapshot = snapshot}}
	result, error := retained_program_name_findings(artifact, &sink, files[:], 8, 512, context.allocator)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Names)
	testing.expect_value(t, result.first, source.Span{1, 4, 4})
	testing.expect_value(t, sink.message_count, 1)
	testing.expect_value(t, sink.error_count, 2)
	testing.expect(t, sink.budget_stopped)
	testing.expect_value(t, sink.messages[0].severity, diagnostic.Severity.Error)
	testing.expect_value(t, sink.messages[0].message, "Redeclaration of 'a' in this scope")
	testing.expect_value(t, len(sink.messages[0].labels), 1)
	testing.expect_value(t, sink.messages[0].labels[0].span, source.Span{1, 0, 1})
}

@(test)
retained_names_findings_allocate_for_actual_demand :: proc(t: ^testing.T) {
	text: [6001]u8
	for &byte in text {byte = 'x'}
	text[3000] = ' '
	name := string(text[:3000])
	snapshot, source_error := source.create_snapshot(1, "input", string(text[:]), context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope := lookup_scope(t, artifact, 0, .Package)
	_, first_error := artifact_symbol(artifact, name, scope, .Constant, 0, false, {1, 0, 3000})
	_, second_error := artifact_symbol(artifact, name, scope, .Constant, 0, false, {1, 3001, 6001})
	if !testing.expect(t, first_error == .None && second_error == .None) {return}
	messages: [2]diagnostic.Message
	labels: [2]diagnostic.Label
	buffer: [8192]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = buffer[:]}
	files := [?]Retained_Declaration_File{{file = 1, snapshot = snapshot}}
	state := Retained_Name_Allocation_Limit{context.allocator, 8192}
	allocator := mem.Allocator{retained_name_limited_allocator, &state}
	result, error := retained_program_name_findings(artifact, &sink, files[:], 4096, 1024 * 1024, allocator)
	if !testing.expect_value(t, error, Error.Uncovered_Construct) {return}
	testing.expect_value(t, result.first, source.Span{1, 3001, 3001})
	testing.expect_value(t, sink.message_count, 1)
	message := sink.messages[0].message
	prefix, suffix := "Redeclaration of '", "' in this scope"
	if !testing.expect_value(t, len(message), len(prefix) + len(name) + len(suffix)) {return}
	testing.expect_value(t, message[:len(prefix)], prefix)
	testing.expect_value(t, message[len(prefix):len(prefix) + len(name)], name)
	testing.expect_value(t, message[len(prefix) + len(name):], suffix)
	sink = Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = buffer[:]}
	_, exhausted := retained_program_name_findings(artifact, &sink, files[:], 8, 3000, allocator)
	testing.expect_value(t, exhausted, Error.Exhausted)
	testing.expect_value(t, sink.message_count, 0)
}

@(test)
retained_names_findings_grow_for_using_collision_labels :: proc(t: ^testing.T) {
	snapshot, source_error := source.create_snapshot(1, "input", "a", context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	scope := lookup_scope(t, artifact, 0, .Package)
	first := lookup_scope(t, artifact, 0, .Package)
	second := lookup_scope(t, artifact, 0, .Package)
	for name in ([?]string{"a", "b", "c", "d", "e", "f", "g", "h", "i", "j"}) {
		_, first_error := artifact_symbol(artifact, name, first, .Constant, 0, false, {1, 0, 1})
		_, second_error := artifact_symbol(artifact, name, second, .Constant, 0, false, {1, 0, 1})
		if !testing.expect(t, first_error == .None && second_error == .None) {return}
	}
	if !testing.expect_value(t, artifact_using(artifact, scope, first, 0, {1, 0, 1}), Error.None) {return}
	if !testing.expect_value(t, artifact_using(artifact, scope, second, 0, {1, 0, 1}), Error.None) {return}
	messages: [16]diagnostic.Message
	labels: [32]diagnostic.Label
	text: [4096]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], labels = labels[:], text = text[:]}
	files := [?]Retained_Declaration_File{{file = 1, snapshot = snapshot}}
	result, error := retained_program_name_findings(artifact, &sink, files[:], 64, 8192, context.allocator)
	testing.expect_value(t, error, Error.Uncovered_Construct)
	testing.expect_value(t, result.stage, Retained_Program_Stage.Names)
	testing.expect_value(t, sink.error_count, 10)
	testing.expect_value(t, sink.label_count, 20)
	testing.expect_value(t, sink.message_count, 1)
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
