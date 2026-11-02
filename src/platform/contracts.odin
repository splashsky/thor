package platform

Process_Result :: struct {
	exit_code: i32,
	stdout: []u8,
	stderr: []u8,
}

Process_Error :: enum {
	None,
	Invalid_Request,
	Launch_Failed,
	Timed_Out,
	Cancelled,
	Abnormal_Exit,
	IO,
	Output_Too_Large,
}

Cancellation :: struct {
	data: rawptr,
	is_cancelled: proc(data: rawptr) -> bool,
}

Process_Request :: struct {
	command: []string,
	working_directory: string,
	environment: []string,
	stdin: []u8,
	deadline_ns: u64,
	cancellation: Cancellation,
}

Process_Outcome :: struct {
	exit_code: i32,
	stdout_bytes: int,
	stderr_bytes: int,
}

Process_Executor :: struct {
	data: rawptr,
	run: proc(data: rawptr, request: Process_Request, stdout, stderr: []u8) -> (Process_Outcome, Process_Error),
}

Output_Transaction :: distinct rawptr

Output_Error :: enum {
	None,
	Invalid_Path,
	Capacity,
	IO,
	Missing_Output,
}

Output_Request :: struct {
	destination: string,
	working_directory: string,
	linker: string,
	objects: []string,
	libraries: []string,
	library_paths: []string,
	environment: []string,
}

Output_Publisher :: struct {
	data: rawptr,
	begin: proc(data: rawptr, request: Output_Request, staged_path: []u8) -> (Output_Transaction, int, Output_Error),
	publish: proc(data: rawptr, transaction: Output_Transaction) -> Output_Error,
	release: proc(data: rawptr, transaction: Output_Transaction) -> Output_Error,
}
