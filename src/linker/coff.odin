package linker

import "../platform"
import "../target"

Error :: enum {
	None,
	Invalid_Input,
	Invalid_Target,
	Insufficient_Buffer,
	Begin_Failed,
	Process_Failed,
	Link_Failed,
	Publish_Failed,
	Invalid_Capability_Result,
}

Outcome :: struct {
	process: platform.Process_Outcome,
	process_error: platform.Process_Error,
	output_error: platform.Output_Error,
	cleanup_error: platform.Output_Error,
}

@(private="package", require_results)
valid_text :: proc(value: string) -> bool {
	if len(value) == 0 {return false}
	for byte in value {if byte == 0 {return false}}
	return true
}

@(private="package", require_results)
valid_input_path :: proc(value: string) -> bool {
	return valid_text(value) && value[0] != '-' && value[0] != '/' && value[0] != '@'
}

@(private="package", require_results)
file_name :: proc(path: string) -> string {
	start := 0
	for i in 0..<len(path) {
		if path[i] == '/' || path[i] == '\\' {start = i + 1}
	}
	return path[start:]
}

@(private="package", require_results)
valid_symbol :: proc(value: string) -> bool {
	if !valid_text(value) {return false}
	for i in 0..<len(value) {
		byte := value[i]
		letter := (byte >= 'a' && byte <= 'z') || (byte >= 'A' && byte <= 'Z') || byte == '_'
		if !letter && (i == 0 || byte < '0' || byte > '9') {return false}
	}
	return true
}

@(private="package", require_results)
valid_environment_entry :: proc(value: string) -> bool {
	if !valid_text(value) {return false}
	for i in 0..<len(value) {
		if value[i] == '=' {return i > 0}
	}
	return false
}

@(private="package")
push_argument :: proc(args: []string, count: ^int, value: string) -> bool {
	if count^ >= len(args) {return false}
	args[count^] = value
	count^ += 1
	return true
}

@(private="package")
push_option :: proc(args: []string, count: ^int, pool: []u8, used: ^int, prefix, value: string) -> bool {
	if count^ >= len(args) || used^ > len(pool) || len(prefix) > len(pool) - used^ || len(value) > len(pool) - used^ - len(prefix) {return false}
	start := used^
	used^ += copy(pool[used^:], prefix)
	used^ += copy(pool[used^:], value)
	args[count^] = string(pool[start:used^])
	count^ += 1
	return true
}

@(private="package", require_results)
abort_link :: proc(publisher: platform.Output_Publisher, transaction: platform.Output_Transaction, result: Outcome, error: Error) -> (Outcome, Error) {
	result := result
	result.cleanup_error = publisher.release(publisher.data, transaction)
	return result, error
}

@(require_results)
link_coff :: proc(request: Request, description: target.Description, executor: platform.Process_Executor, publisher: platform.Output_Publisher, staged_path: []u8, arguments: []string, option_bytes, stdout, stderr: []u8) -> (result: Outcome, error: Error) {
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return result, .Invalid_Target}
	if executor.run == nil || publisher.begin == nil || publisher.publish == nil || publisher.release == nil || !valid_text(request.linker) || !valid_text(request.working_directory) || !valid_text(request.output) || len(request.environment) == 0 || len(request.objects) == 0 {return result, .Invalid_Input}
	if file_name(request.output) == "" || file_name(request.output) == "." || file_name(request.output) == ".." {return result, .Invalid_Input}
	if request.cancellation.is_cancelled == nil && request.cancellation.data != nil {return result, .Invalid_Input}
	if request.mode == .Console_Executable {
		if !valid_symbol(request.entry) {return result, .Invalid_Input}
	} else if request.mode == .Shared_Library {
		if request.entry != "" || len(request.exports) == 0 {return result, .Invalid_Input}
	} else {return result, .Invalid_Input}
	for path in request.objects {if !valid_input_path(path) || path == request.output {return result, .Invalid_Input}}
	for path in request.libraries {if !valid_input_path(path) || path == request.output {return result, .Invalid_Input}}
	for path in request.library_paths {if !valid_text(path) {return result, .Invalid_Input}}
	for name in request.exports {if !valid_symbol(name) {return result, .Invalid_Input}}
	for item in request.environment {if !valid_environment_entry(item) {return result, .Invalid_Input}}
	output_request := platform.Output_Request{destination = request.output, working_directory = request.working_directory, linker = request.linker, objects = request.objects, libraries = request.libraries, library_paths = request.library_paths, environment = request.environment}
	transaction, path_count, begin_error := publisher.begin(publisher.data, output_request, staged_path)
	if begin_error != .None {
		result.output_error = begin_error
		if transaction != nil {result.cleanup_error = publisher.release(publisher.data, transaction)}
		return result, .Begin_Failed
	}
	if transaction == nil || path_count <= 0 || path_count > len(staged_path) {
		if transaction != nil {result.cleanup_error = publisher.release(publisher.data, transaction)}
		return result, .Invalid_Capability_Result
	}
	stage_name := string(staged_path[:path_count])
	if !valid_text(stage_name) || stage_name == request.output || stage_name == request.linker || file_name(stage_name) != file_name(request.output) {return abort_link(publisher, transaction, result, .Invalid_Capability_Result)}
	for input in request.objects {if stage_name == input {return abort_link(publisher, transaction, result, .Invalid_Capability_Result)}}
	for input in request.libraries {if stage_name == input {return abort_link(publisher, transaction, result, .Invalid_Capability_Result)}}
	count, used := 0, 0
	if !push_argument(arguments, &count, request.linker) || !push_argument(arguments, &count, "/nologo") || !push_argument(arguments, &count, "/machine:x64") || !push_argument(arguments, &count, "/nodefaultlib") || !push_option(arguments, &count, option_bytes, &used, "/out:", stage_name) {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}
	if request.mode == .Console_Executable {
		if !push_argument(arguments, &count, "/subsystem:console") || !push_option(arguments, &count, option_bytes, &used, "/entry:", request.entry) {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}
	} else if !push_argument(arguments, &count, "/dll") || !push_argument(arguments, &count, "/noentry") {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}
	for path in request.library_paths {if !push_option(arguments, &count, option_bytes, &used, "/libpath:", path) {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}}
	for path in request.objects {if !push_argument(arguments, &count, path) {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}}
	for path in request.libraries {if !push_argument(arguments, &count, path) {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}}
	for name in request.exports {if !push_option(arguments, &count, option_bytes, &used, "/export:", name) {return abort_link(publisher, transaction, result, .Insufficient_Buffer)}}
	process_request := platform.Process_Request{command = arguments[:count], working_directory = request.working_directory, environment = request.environment, stdin = nil, deadline_ns = request.deadline_ns, cancellation = request.cancellation}
	result.process, result.process_error = executor.run(executor.data, process_request, stdout, stderr)
	if result.process.stdout_bytes < 0 || result.process.stdout_bytes > len(stdout) || result.process.stderr_bytes < 0 || result.process.stderr_bytes > len(stderr) {
		result.process.stdout_bytes = 0
		result.process.stderr_bytes = 0
		return abort_link(publisher, transaction, result, .Invalid_Capability_Result)
	}
	if result.process_error != .None {return abort_link(publisher, transaction, result, .Process_Failed)}
	if result.process.exit_code != 0 {return abort_link(publisher, transaction, result, .Link_Failed)}
	result.output_error = publisher.publish(publisher.data, transaction)
	if result.output_error != .None {return abort_link(publisher, transaction, result, .Publish_Failed)}
	result.cleanup_error = publisher.release(publisher.data, transaction)
	return result, .None
}
