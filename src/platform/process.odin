package platform

@(require_results)
windows_unlimited_process_executor :: proc() -> Process_Executor {
	return {nil, windows_unlimited_process_run}
}

when ODIN_OS != .Windows {
	@(private="package")
	windows_unlimited_process_run :: proc(data: rawptr, request: Process_Request, stdout, stderr: []u8) -> (Process_Outcome, Process_Error) {
		_ = data; _ = request; _ = stdout; _ = stderr
		return {}, .Invalid_Request
	}
}
