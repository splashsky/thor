package driver

import "core:mem"
import "core:testing"

import "../platform"
import "../source"

@(private="package")
source_file_test_read :: proc(path: string, out: []u8) -> (int, platform.File_Error) {
	if path == "missing" {return 0, .Not_Found}
	if path == "bad-count" {return len(out) + 1, .None}
	text := "package main\nmain :: proc() {}\n"
	size := len(text)
	if path == "large" {size = 65537}
	if len(out) < size {return 0, .Too_Large}
	for i in 0..<size {out[i] = ' '}
	copy(out, text)
	return size, .None
}

@(test)
compose_source_file_reads_growing_buffers_and_owns_the_snapshot :: proc(t: ^testing.T) {
	fs := platform.File_System{read_file = source_file_test_read}
	for path in ([?]string{"small", "large"}) {
		result, error := compose_source_file(fs, path, context.allocator, Build_Config{"windows", "amd64"})
		if !testing.expect_value(t, error, Source_Read_Error.None) {continue}
		testing.expect_value(t, result.tool_failure, "")
		testing.expect(t, result.complete && !result.has_errors)
		view, view_error := source.view(result.snapshot)
		if testing.expect_value(t, view_error, source.Error.None) {
			testing.expect_value(t, view.name, path)
			text := "package main\nmain :: proc() {}\n"
			testing.expect_value(t, view.text[:len(text)], text)
			if path == "large" {testing.expect_value(t, len(view.text), 65537)}
		}
		destroy_source_result(&result)
	}
}

@(test)
compose_source_file_preserves_read_and_allocation_failures :: proc(t: ^testing.T) {
	fs := platform.File_System{read_file = source_file_test_read}
	for path in ([?]string{"missing", "bad-count"}) {
		result, error := compose_source_file(fs, path, context.allocator, Build_Config{"windows", "amd64"})
		testing.expect_value(t, error, Source_Read_Error.Cannot_Read)
		testing.expect(t, result.owner == nil && result.snapshot == nil)
		destroy_source_result(&result)
	}
	result, error := compose_source_file({}, "small", context.allocator, Build_Config{"windows", "amd64"})
	testing.expect_value(t, error, Source_Read_Error.Cannot_Read)
	destroy_source_result(&result)
	for allocations in 0..=1 {
		state := Fragment_Failure_Allocator{backing = context.allocator, remaining = allocations}
		allocator := mem.Allocator{fragment_failure_allocator, &state}
		failed, allocation_error := compose_source_file(fs, "large", allocator, Build_Config{"windows", "amd64"})
		testing.expect_value(t, allocation_error, Source_Read_Error.Out_Of_Memory)
		testing.expect(t, failed.owner == nil && failed.snapshot == nil)
		destroy_source_result(&failed)
	}
}
