package source

File_ID :: distinct u32

Span :: struct {
	file: File_ID,
	start: u64,
	end: u64,
}

Snapshot :: distinct rawptr

Error :: enum {
	None,
	Invalid_File,
	Invalid_Name,
	Invalid_Allocator,
	Allocation_Failed,
	Too_Large,
	Invalid_Snapshot,
	Invalid_Offset,
	Invalid_Span,
	Invalid_Line,
}

View :: struct {
	file: File_ID,
	name: string,
	text: string,
	line_count: u64,
}

Position :: struct {
	line: u64,
	column: u64,
	byte_column: u64,
}
