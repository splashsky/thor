package source

import "core:mem"
import "core:testing"

@(test)
snapshot_owns_its_bytes :: proc(t: ^testing.T) {
	name := [5]u8{'i', 'n', 'p', 'u', 't'}
	text := [3]u8{'a', '\n', 0xff}
	snapshot, error := create_snapshot(7, string(name[:]), string(text[:]), context.allocator)
	if !testing.expect_value(t, error, Error.None) {
		return
	}
	defer destroy_snapshot(&snapshot)
	name[0] = 'x'
	text[0] = 'z'
	got, view_error := view(snapshot)
	testing.expect_value(t, view_error, Error.None)
	testing.expect_value(t, got.file, File_ID(7))
	testing.expect_value(t, got.name, "input")
	testing.expect_value(t, got.text, "a\n\xff")
	testing.expect_value(t, got.line_count, u64(2))
}

@(test)
empty_snapshot_has_a_line_and_eof :: proc(t: ^testing.T) {
	snapshot, error := create_snapshot(1, "input", "", context.allocator)
	if !testing.expect_value(t, error, Error.None) {
		return
	}
	defer destroy_snapshot(&snapshot)
	got, _ := view(snapshot)
	testing.expect_value(t, got.line_count, u64(1))
	position, location_error := locate(snapshot, 0)
	testing.expect_value(t, location_error, Error.None)
	testing.expect_value(t, position, Position{1, 1, 1})
	span, line_error := line_span(snapshot, 1)
	testing.expect_value(t, line_error, Error.None)
	testing.expect_value(t, span, Span{1, 0, 0})
	testing.expect_value(t, validate_span(snapshot, span), Error.None)
}

@(test)
locations_preserve_bytes_and_count_scalars :: proc(t: ^testing.T) {
	snapshot, error := create_snapshot(1, "input", "a\r\nλ\t🙂\nz", context.allocator)
	if !testing.expect_value(t, error, Error.None) {
		return
	}
	defer destroy_snapshot(&snapshot)
	offsets := [?]u64{0, 1, 2, 3, 5, 6, 10, 11, 12}
	expected := [?]Position{
		{1, 1, 1}, {1, 2, 2}, {1, 3, 3},
		{2, 1, 1}, {2, 2, 3}, {2, 3, 4}, {2, 4, 8},
		{3, 1, 1}, {3, 2, 2},
	}
	for offset, i in offsets {
		position, location_error := locate(snapshot, offset)
		testing.expect_value(t, location_error, Error.None)
		testing.expect_value(t, position, expected[i])
	}
	for offset in ([?]u64{4, 7, 8, 9, 13, max(u64)}) {
		_, location_error := locate(snapshot, offset)
		testing.expect_value(t, location_error, Error.Invalid_Offset)
	}
	expected_spans := [?]Span{{1, 0, 1}, {1, 3, 10}, {1, 11, 12}}
	for expected_span, i in expected_spans {
		span, line_error := line_span(snapshot, u64(i + 1))
		testing.expect_value(t, line_error, Error.None)
		testing.expect_value(t, span, expected_span)
	}
}

@(test)
locations_match_reference_examples :: proc(t: ^testing.T) {
	Example :: struct {
		text: string,
		offset: u64,
		position: Position,
	}
	examples := [?]Example{
		{"package main\nmain :: proc() { missing() }\n", 30, {2, 18, 18}},
		{"package main\r\nmain :: proc() { missing() }\r\n", 31, {2, 18, 18}},
		{"package main\nmain :: proc() { _ = \"λ🙂\"; missing() }\n", 44, {2, 28, 32}},
		{"package main\nmain :: proc() {\tmissing() }\n", 30, {2, 18, 18}},
		{"\ufeffpackage main; value :: missing; main :: proc() {}", 26, {1, 25, 27}},
		{"package main\nmain :: proc() { _ = \"e\u0301\"; missing() }", 41, {2, 28, 29}},
	}
	for example in examples {
		snapshot, error := create_snapshot(1, "input", example.text, context.allocator)
		if !testing.expect_value(t, error, Error.None) {
			return
		}
		position, location_error := locate(snapshot, example.offset)
		testing.expect_value(t, location_error, Error.None)
		testing.expect_value(t, position, example.position)
		destroy_snapshot(&snapshot)
	}
}

@(test)
invalid_encoding_and_bare_carriage_returns_are_preserved :: proc(t: ^testing.T) {
	snapshot, error := create_snapshot(1, "input", "\xffa\xc2\rb\n", context.allocator)
	if !testing.expect_value(t, error, Error.None) {
		return
	}
	defer destroy_snapshot(&snapshot)
	for offset in 0..=5 {
		position, location_error := locate(snapshot, u64(offset))
		testing.expect_value(t, location_error, Error.None)
		testing.expect_value(t, position, Position{1, u64(offset + 1), u64(offset + 1)})
	}
	span, line_error := line_span(snapshot, 1)
	testing.expect_value(t, line_error, Error.None)
	testing.expect_value(t, span, Span{1, 0, 5})
	last, last_error := line_span(snapshot, 2)
	testing.expect_value(t, last_error, Error.None)
	testing.expect_value(t, last, Span{1, 6, 6})
	position, location_error := locate(snapshot, 6)
	testing.expect_value(t, location_error, Error.None)
	testing.expect_value(t, position, Position{2, 1, 1})
}

@(test)
invalid_spans_and_lines_are_rejected :: proc(t: ^testing.T) {
	snapshot, error := create_snapshot(1, "input", "λ", context.allocator)
	if !testing.expect_value(t, error, Error.None) {
		return
	}
	defer destroy_snapshot(&snapshot)
	for span in ([?]Span{{0, 0, 0}, {2, 0, 1}, {1, 2, 1}, {1, 0, 3}, {1, 0, max(u64)}}) {
		testing.expect_value(t, validate_span(snapshot, span), Error.Invalid_Span)
	}
	testing.expect_value(t, validate_span(snapshot, Span{1, 0, 2}), Error.None)
	testing.expect_value(t, validate_span(snapshot, Span{1, 1, 1}), Error.None)
	for line in ([?]u64{0, 2, max(u64)}) {
		_, line_error := line_span(snapshot, line)
		testing.expect_value(t, line_error, Error.Invalid_Line)
	}
}

@(test)
empty_handles_and_invalid_creation_fail_cleanly :: proc(t: ^testing.T) {
	_, view_error := view(nil)
	testing.expect_value(t, view_error, Error.Invalid_Snapshot)
	_, location_error := locate(nil, 0)
	testing.expect_value(t, location_error, Error.Invalid_Snapshot)
	_, line_error := line_span(nil, 1)
	testing.expect_value(t, line_error, Error.Invalid_Snapshot)
	testing.expect_value(t, validate_span(nil, {}), Error.Invalid_Snapshot)
	_, id_error := create_snapshot(0, "input", "", context.allocator)
	testing.expect_value(t, id_error, Error.Invalid_File)
	_, name_error := create_snapshot(1, "", "", context.allocator)
	testing.expect_value(t, name_error, Error.Invalid_Name)
	_, allocator_error := create_snapshot(1, "input", "", {})
	testing.expect_value(t, allocator_error, Error.Invalid_Allocator)
	snapshot, error := create_snapshot(1, "input", "", context.allocator)
	testing.expect_value(t, error, Error.None)
	destroy_snapshot(&snapshot)
	testing.expect(t, snapshot == nil)
	destroy_snapshot(&snapshot)
	destroy_snapshot(nil)
}

@(private="package")
Allocation_Probe :: struct {
	backing: mem.Allocator,
	calls: int,
	fail_at: int,
	outstanding: int,
	silent: bool,
}

@(private="package")
probe_allocate :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, location := #caller_location) -> ([]u8, mem.Allocator_Error) {
	probe := (^Allocation_Probe)(data)
	allocating := mode == .Alloc || mode == .Alloc_Non_Zeroed
	if allocating {
		probe.calls += 1
		if probe.calls == probe.fail_at {
			return nil, nil if probe.silent else mem.Allocator_Error.Out_Of_Memory
		}
	}
	result, error := probe.backing.procedure(probe.backing.data, mode, size, alignment, old_memory, old_size, location)
	if allocating && raw_data(result) != nil {
		probe.outstanding += 1
	} else if mode == .Free && old_memory != nil && error == nil {
		probe.outstanding -= 1
	}
	return result, error
}

@(test)
every_allocation_failure_releases_partial_state :: proc(t: ^testing.T) {
	for silent in ([?]bool{false, true}) {
		for fail_at in 1..=4 {
			probe := Allocation_Probe{backing = context.allocator, fail_at = fail_at, silent = silent}
			allocator := mem.Allocator{procedure = probe_allocate, data = &probe}
			snapshot, error := create_snapshot(1, "input", "a\nb", allocator)
			testing.expect(t, snapshot == nil)
			testing.expect_value(t, error, Error.Allocation_Failed)
			testing.expect_value(t, probe.outstanding, 0)
		}
	}
	probe := Allocation_Probe{backing = context.allocator}
	allocator := mem.Allocator{procedure = probe_allocate, data = &probe}
	snapshot, error := create_snapshot(1, "input", "a\nb", allocator)
	testing.expect_value(t, error, Error.None)
	testing.expect_value(t, probe.outstanding, 4)
	destroy_snapshot(&snapshot)
	testing.expect_value(t, probe.outstanding, 0)
}
