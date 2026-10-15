package source

File_ID :: distinct u32

Span :: struct {
	file: File_ID,
	start: u64,
	end: u64,
}
