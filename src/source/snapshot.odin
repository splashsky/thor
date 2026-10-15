package source

import "core:mem"
import "core:unicode/utf8"

@(private="package")
Snapshot_Data :: struct {
	allocator: mem.Allocator,
	file: File_ID,
	name: string,
	text: string,
	lines: []u64,
}

@(require_results)
create_snapshot :: proc(file: File_ID, name, text: string, allocator: mem.Allocator) -> (Snapshot, Error) {
	if file == 0 {
		return nil, .Invalid_File
	}
	if len(name) == 0 {
		return nil, .Invalid_Name
	}
	if allocator.procedure == nil {
		return nil, .Invalid_Allocator
	}
	line_count := 1
	for i in 0..<len(text) {
		if text[i] == '\n' {
			if line_count == max(int) / size_of(u64) {
				return nil, .Too_Large
			}
			line_count += 1
		}
	}
	data, allocation_error := new(Snapshot_Data, allocator)
	if allocation_error != nil || data == nil {
		return nil, .Allocation_Failed
	}
	data.allocator = allocator
	data.file = file
	snapshot := Snapshot(data)
	succeeded := false
	defer if !succeeded {
		destroy_snapshot(&snapshot)
	}
	name_bytes, name_error := make([]u8, len(name), allocator)
	if name_error != nil || len(name_bytes) != len(name) {
		return nil, .Allocation_Failed
	}
	copy(name_bytes, name)
	data.name = string(name_bytes)
	if len(text) > 0 {
		text_bytes, text_error := make([]u8, len(text), allocator)
		if text_error != nil || len(text_bytes) != len(text) {
			return nil, .Allocation_Failed
		}
		copy(text_bytes, text)
		data.text = string(text_bytes)
	}
	lines, lines_error := make([]u64, line_count, allocator)
	if lines_error != nil || len(lines) != line_count {
		return nil, .Allocation_Failed
	}
	data.lines = lines
	next := 1
	for i in 0..<len(text) {
		if text[i] == '\n' {
			data.lines[next] = u64(i) + 1
			next += 1
		}
	}
	succeeded = true
	return snapshot, .None
}

destroy_snapshot :: proc(snapshot: ^Snapshot) {
	if snapshot == nil || snapshot^ == nil {
		return
	}
	data := (^Snapshot_Data)(snapshot^)
	allocator := data.allocator
	delete(data.name, allocator)
	delete(data.text, allocator)
	delete(data.lines, allocator)
	free(data, allocator)
	snapshot^ = nil
}

@(require_results)
view :: proc "contextless" (snapshot: Snapshot) -> (View, Error) {
	if snapshot == nil {
		return {}, .Invalid_Snapshot
	}
	data := (^Snapshot_Data)(snapshot)
	return View{data.file, data.name, data.text, u64(len(data.lines))}, .None
}

@(require_results)
validate_span :: proc "contextless" (snapshot: Snapshot, span: Span) -> Error {
	if snapshot == nil {
		return .Invalid_Snapshot
	}
	data := (^Snapshot_Data)(snapshot)
	if span.file != data.file || span.start > span.end || span.end > u64(len(data.text)) {
		return .Invalid_Span
	}
	return .None
}

@(require_results)
locate :: proc "contextless" (snapshot: Snapshot, offset: u64) -> (Position, Error) {
	if snapshot == nil {
		return {}, .Invalid_Snapshot
	}
	data := (^Snapshot_Data)(snapshot)
	if offset > u64(len(data.text)) {
		return {}, .Invalid_Offset
	}
	low, high := 0, len(data.lines)
	for low + 1 < high {
		middle := low + (high - low) / 2
		if data.lines[middle] <= offset {
			low = middle
		} else {
			high = middle
		}
	}
	start := data.lines[low]
	column: u64 = 1
	for i := int(start); u64(i) < offset; {
		_, width := utf8.decode_rune(data.text[i:])
		if u64(i + width) > offset {
			return {}, .Invalid_Offset
		}
		i += width
		column += 1
	}
	return Position{u64(low) + 1, column, offset - start + 1}, .None
}

@(require_results)
line_span :: proc "contextless" (snapshot: Snapshot, line: u64) -> (Span, Error) {
	if snapshot == nil {
		return {}, .Invalid_Snapshot
	}
	data := (^Snapshot_Data)(snapshot)
	if line == 0 || line > u64(len(data.lines)) {
		return {}, .Invalid_Line
	}
	start := data.lines[int(line - 1)]
	end := u64(len(data.text))
	if line < u64(len(data.lines)) {
		end = data.lines[int(line)] - 1
		if end > start && data.text[int(end - 1)] == '\r' {
			end -= 1
		}
	}
	return Span{data.file, start, end}, .None
}
