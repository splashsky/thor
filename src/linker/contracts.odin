package linker

import "../platform"

Mode :: enum {
	Invalid,
	Console_Executable,
	Shared_Library,
}

Request :: struct {
	linker: string,
	working_directory: string,
	environment: []string,
	objects: []string,
	libraries: []string,
	library_paths: []string,
	output: string,
	mode: Mode,
	entry: string,
	exports: []string,
	deadline_ns: u64,
	cancellation: platform.Cancellation,
}
