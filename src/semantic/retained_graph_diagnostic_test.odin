package semantic

import "../diagnostic"
import "../source"
import "core:testing"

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
