package semantic

import "../diagnostic"
import "../source"
import "core:mem"
import "core:testing"

@(test)
retained_program_sink_grows_for_warnings_and_long_messages :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	sink := Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena), error_limit = 1}
	long: [8192]u8
	for &byte in long {byte = 'x'}
	labels := [?]diagnostic.Label{{{1, 0, 0}, "first"}, {{1, 1, 1}, "second"}}
	notes := [?]string{"first note", "second note"}
	warning := diagnostic.Message{"TEST", .Warning, {1, 0, 0}, string(long[:]), labels[:], notes[:], ""}
	if !testing.expect_value(t, retained_record_diagnostic(&sink, warning), Error.None) {return}
	snapshot := sink
	for _ in 0..<100 {
		if !testing.expect_value(t, retained_record_diagnostic(&sink, warning), Error.None) {return}
	}
	testing.expect_value(t, sink.message_count, 101)
	testing.expect_value(t, sink.error_count, 0)
	testing.expect_value(t, sink.messages[0].message, string(long[:]))
	testing.expect_value(t, sink.messages[100].labels[1].message, "second")
	testing.expect_value(t, sink.messages[100].notes[1], "second note")
	sink = snapshot
	testing.expect_value(t, sink.messages[0].message, string(long[:]))
	testing.expect_value(t, sink.messages[0].labels[0].message, "first")
	if !testing.expect_value(t, retained_record_diagnostic(&sink, warning), Error.None) {return}
	finding := diagnostic.Message{"TEST", .Error, {1, 1, 1}, "error", nil, nil, ""}
	testing.expect_value(t, retained_record_diagnostic(&sink, finding), Error.None)
	testing.expect_value(t, retained_record_diagnostic(&sink, finding), Error.Diagnostic_Limit)
	testing.expect_value(t, sink.message_count, 3)
	testing.expect_value(t, sink.error_count, 2)
	testing.expect(t, sink.budget_stopped)
}

@(test)
retained_program_sink_keeps_all_held_warnings_past_the_error_limit :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	sink := Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena), error_limit = 1}
	held: [100]diagnostic.Message
	for &message in held {message = {"TEST", .Warning, {1, 0, 0}, "warning", nil, nil, ""}}
	held[40].severity = .Error
	held[80].severity = .Error
	testing.expect_value(t, retained_program_release_held(&sink, held[:]), Error.Diagnostic_Limit)
	testing.expect_value(t, sink.message_count, 99)
	testing.expect_value(t, sink.error_count, 2)
	testing.expect_value(t, sink.messages[98].severity, diagnostic.Severity.Warning)
	testing.expect(t, sink.budget_stopped)
}

@(test)
retained_program_sink_reserve_failure_is_atomic :: proc(t: ^testing.T) {
	limit := Retained_Name_Allocation_Limit{context.allocator, 1024}
	backing := mem.Allocator{retained_name_limited_allocator, &limit}
	storage := Retained_Diagnostic_Storage{backing = backing, blocks = make([dynamic][]u8, 0, 0, backing)}
	defer retained_diagnostic_storage_destroy(&storage)
	sink := Retained_Diagnostic_Sink{growth_allocator = {retained_diagnostic_storage_allocator, &storage}, error_limit = 3}
	testing.expect_value(t, retained_diagnostic_reserve(&sink, 1, 1, 1, 8192), Error.Allocation_Failed)
	testing.expect_value(t, len(sink.messages), 0)
	testing.expect_value(t, len(sink.labels), 0)
	testing.expect_value(t, len(sink.notes), 0)
	testing.expect_value(t, len(sink.text), 0)
	testing.expect_value(t, sink.message_count, 0)
	testing.expect_value(t, sink.error_count, 0)
	testing.expect_value(t, sink.error_limit, 3)
	testing.expect(t, !sink.budget_stopped)
	testing.expect_value(t, retained_diagnostic_reserve(&sink, 1, max(int), 0, 0), Error.Too_Large)
	testing.expect_value(t, len(sink.messages), 0)
	testing.expect_value(t, len(sink.labels), 0)
	testing.expect_value(t, retained_diagnostic_reserve(&sink, 1, 1, 1, 20), Error.None)
}

@(test)
retained_program_sink_grows_while_merging_notes :: proc(t: ^testing.T) {
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	snapshot, error := source.create_snapshot(1, "input", "a", context.allocator)
	if !testing.expect_value(t, error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	files := [?]Retained_Declaration_File{{file = 1, snapshot = snapshot}}
	sink := Retained_Diagnostic_Sink{growth_allocator = mem.dynamic_arena_allocator(&arena)}
	first := [?]string{"a", "b", "c", "d", "e", "f", "g"}
	second := [?]string{"g", "h", "i", "j", "k", "l", "m"}
	items := [?]diagnostic.Message{
		{"TEST", .Warning, {1, 0, 1}, "first", nil, first[:], ""},
		{"TEST", .Warning, {1, 0, 1}, "second", nil, second[:], ""},
	}
	for item in items {if !testing.expect_value(t, retained_record_diagnostic(&sink, item), Error.None) {return}}
	if !testing.expect_value(t, retained_program_sort_findings(&sink, files[:]), Error.None) {return}
	testing.expect_value(t, sink.message_count, 1)
	testing.expect_value(t, sink.messages[0].message, "first")
	if !testing.expect_value(t, len(sink.messages[0].notes), 13) {return}
	testing.expect_value(t, sink.messages[0].notes[6], "g")
	testing.expect_value(t, sink.messages[0].notes[12], "m")
}

@(test)
retained_program_releases_held_errors_before_stopping :: proc(t: ^testing.T) {
	messages: [8]diagnostic.Message
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], text = text[:], error_limit = 2}
	held := [?]diagnostic.Message{
		{"TEST", .Error, {1, 0, 1}, "one", nil, nil, ""},
		{"TEST", .Warning, {1, 1, 2}, "warning", nil, nil, ""},
		{"TEST", .Error, {1, 2, 3}, "two", nil, nil, ""},
		{"TEST", .Error, {1, 3, 4}, "three", nil, nil, ""},
		{"TEST", .Warning, {1, 4, 5}, "last warning", nil, nil, ""},
	}
	testing.expect_value(t, retained_program_release_held(&sink, held[:]), Error.Diagnostic_Limit)
	testing.expect_value(t, sink.message_count, 4)
	testing.expect_value(t, sink.error_count, 3)
	testing.expect_value(t, sink.messages[3].message, "last warning")
	testing.expect(t, sink.budget_stopped)
	promoted := Retained_Diagnostic_Sink{messages = messages[:], text = text[:], error_limit = 1, warnings_as_errors = true}
	testing.expect_value(t, retained_program_release_held(&promoted, held[:]), Error.Diagnostic_Limit)
	testing.expect_value(t, promoted.message_count, 1)
	testing.expect_value(t, promoted.error_count, 5)
}

@(test)
retained_program_sorts_and_merges_reference_positions :: proc(t: ^testing.T) {
	a, a_error := source.create_snapshot(1, "a.odin", "abcdef", context.allocator)
	if !testing.expect_value(t, a_error, source.Error.None) {return}
	defer source.destroy_snapshot(&a)
	b, b_error := source.create_snapshot(2, "b.odin", "abcdef", context.allocator)
	if !testing.expect_value(t, b_error, source.Error.None) {return}
	defer source.destroy_snapshot(&b)
	files := [?]Retained_Declaration_File{{file = 1, snapshot = a}, {file = 2, snapshot = b}}
	messages: [5]diagnostic.Message
	notes: [8]string
	text: [256]u8
	sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
	first_notes := [?]string{"first"}
	second_notes := [?]string{"first", "second"}
	items := [?]diagnostic.Message{
		{"TEST", .Error, {1, 4, 5}, "later", nil, nil, ""},
		{"TEST", .Warning, {2, 1, 2}, "other file", nil, nil, ""},
		{"TEST", .Error, {1, 1, 2}, "first", nil, first_notes[:], ""},
		{"TEST", .Error, {1, 1, 2}, "duplicate", nil, second_notes[:], ""},
	}
	for item in items {if !testing.expect_value(t, retained_record_diagnostic(&sink, item), Error.None) {return}}
	testing.expect_value(t, retained_program_sort_findings(&sink, files[:]), Error.None)
	testing.expect_value(t, sink.message_count, 3)
	testing.expect_value(t, sink.messages[0].message, "first")
	testing.expect_value(t, sink.messages[0].notes[0], "first")
	testing.expect_value(t, sink.messages[0].notes[1], "second")
	testing.expect_value(t, sink.messages[1].message, "other file")
	testing.expect_value(t, sink.messages[2].message, "later")
	invalid := Retained_Diagnostic_Sink{messages = messages[:1], message_count = 1}
	invalid.messages[0].primary.file = 3
	testing.expect_value(t, retained_program_sort_findings(&invalid, files[:]), Error.Invalid_Value)
}

// Reference: m3_overlapping_cycle_heads with -max-error-count:4 and :10.
@(test)
retained_program_cycle_ties_follow_reference_sort :: proc(t: ^testing.T) {
	text := "package main\nA :: struct{b:B}\nB :: struct{c:C}\nC :: struct{a:A,b:B}\nmain :: proc() {}\n"
	snapshot, snapshot_error := source.create_snapshot(1, "main.odin", text, context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	files := [?]Retained_Declaration_File{{file = 1, snapshot = snapshot}}
	items := [?]diagnostic.Message{
		{"TEST", .Error, {1, 13, 13}, "Illegal declaration cycle of `A`", nil, nil, ""},
		{"TEST", .Error, {1, 13, 13}, "\tA refers to", nil, nil, ""},
		{"TEST", .Error, {1, 13, 13}, "\tA refers to", nil, nil, ""},
		{"TEST", .Error, {1, 30, 30}, "\tB refers to", nil, nil, ""},
		{"TEST", .Error, {1, 30, 30}, "\tB refers to", nil, nil, ""},
		{"TEST", .Error, {1, 47, 47}, "\tC refers to", nil, nil, ""},
		{"TEST", .Error, {1, 47, 47}, "\tC refers to", nil, nil, ""},
		{"TEST", .Error, {1, 13, 13}, "\tA", nil, nil, ""},
		{"TEST", .Error, {1, 61, 62}, "'A' is not a type", nil, nil, ""},
		{"TEST", .Error, {1, 30, 30}, "Illegal declaration cycle of `B`", nil, nil, ""},
	}
	for example in ([?]struct {limit: int, b_headline: string}{
		{4, "\tB refers to"}, {10, "Illegal declaration cycle of `B`"},
	}) {
		messages: [10]diagnostic.Message
		storage: [1024]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = storage[:], error_limit = example.limit}
		for item in items[:example.limit] {
			if !testing.expect_value(t, retained_record_diagnostic(&sink, item), Error.None) {return}
		}
		if !testing.expect_value(t, retained_program_sort_findings(&sink, files[:]), Error.None) {return}
		if !testing.expect(t, sink.message_count >= 2) {return}
		testing.expect_value(t, sink.messages[0].message, "Illegal declaration cycle of `A`")
		testing.expect_value(t, sink.messages[1].message, example.b_headline)
	}
}
