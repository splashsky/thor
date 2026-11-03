package driver

import "core:mem"

import "../diagnostic"
import "../platform"
import "../source"

Source_Owner :: distinct rawptr

Source_Result :: struct {
	snapshot: source.Snapshot,
	messages: []diagnostic.Message,
	finding_count: int,
	has_errors: bool,
	parse_phase: bool,
	complete: bool,
	tool_failure: string,
	owner: Source_Owner,
}

Source_Read_Error :: enum {
	None,
	Out_Of_Memory,
	Cannot_Read,
}

@(require_results)
compose_source_file :: proc(fs: platform.File_System, path: string, allocator: mem.Allocator, config: Build_Config, package_suffix := "", error_limit := 36, environment: platform.Environment = {}, build_root := "", flags: []string = nil, warnings_as_errors := false, options: Check_Options = {}) -> (Source_Result, Source_Read_Error) {
	_, valid_target := check_description_for_config(config)
	if !valid_target {return Source_Result{tool_failure = "target"}, .None}
	if fs.read_file == nil {return {}, .Cannot_Read}
	buffer: []u8
	defer if buffer != nil {delete(buffer, allocator)}
	capacity := 65536
	for {
		buffer = make([]u8, capacity, allocator)
		if buffer == nil {return {}, .Out_Of_Memory}
		size, error := fs.read_file(path, buffer)
		if error == .None {
			if size < 0 || size > len(buffer) {return {}, .Cannot_Read}
			if build_root == "" {return compose_source(path, string(buffer[:size]), allocator, config, package_suffix, error_limit, warnings_as_errors, options), .None}
			graph := graph_create(fs, allocator)
			defer graph_free(&graph)
			_ = graph_prepare_collections(&graph, environment, build_root, flags)
			if graph.tool_failure {return Source_Result{tool_failure = "imports"}, .None}
			canonical := graph_canonical(&graph, path)
			separator := len(canonical)
			for separator > 0 && canonical[separator - 1] != '/' && canonical[separator - 1] != '\\' {separator -= 1}
			if separator == 0 || graph.tool_failure {return Source_Result{tool_failure = "imports"}, .None}
			index := graph_package(&graph, canonical[:separator], true)
			if index < 0 || graph.tool_failure {return Source_Result{tool_failure = "imports"}, .None}
			import_context := Import_Context{graph = &graph, package_index = index}
			defer if import_context.entries != nil {delete(import_context.entries, allocator)}
			result := compose_source_internal(path, string(buffer[:size]), allocator, config, package_suffix, error_limit, &import_context, warnings_as_errors, options)
			if graph.tool_failure {result.tool_failure = "imports"}
			return result, .None
		}
		if error != .Too_Large || capacity > max(int) / 2 {return {}, .Cannot_Read}
		delete(buffer, allocator)
		buffer = nil
		capacity *= 2
	}
}

@(require_results)
compose_source :: proc(name, text: string, allocator: mem.Allocator, config: Build_Config, package_suffix := "", error_limit := 36, warnings_as_errors := false, options: Check_Options = {}) -> Source_Result {
	return compose_source_internal(name, text, allocator, config, package_suffix, error_limit, nil, warnings_as_errors, options)
}

@(private="package", require_results)
compose_source_internal :: proc(name, text: string, allocator: mem.Allocator, config: Build_Config, package_suffix: string, error_limit: int, import_context: ^Import_Context, warnings_as_errors: bool, options: Check_Options) -> Source_Result {
	_, valid_target := check_description_for_config(config)
	if !valid_target {return Source_Result{tool_failure = "target"}}
	owner, err := new(Check_Bundle, allocator)
	if err != nil || owner == nil {return Source_Result{tool_failure = "allocate"}}
	if error_limit <= 0 {
		owner^ = Check_Bundle{allocator = allocator}
		return Source_Result{tool_failure = "budget", owner = Source_Owner(owner)}
	}
	budget := diagnostic.Budget{limit = error_limit}
	owner^ = check_text(name, text, allocator, config, package_suffix, budget = &budget, import_context = import_context, warnings_as_errors = warnings_as_errors, options = options)
	return Source_Result{
		snapshot = owner.snapshot,
		messages = owner.messages[:owner.finding_count],
		finding_count = owner.finding_count,
		has_errors = owner.has_errors,
		parse_phase = owner.parse_phase,
		complete = owner.complete,
		tool_failure = owner.tool_failure,
		owner = Source_Owner(owner),
	}
}

destroy_source_result :: proc(result: ^Source_Result) {
	if result == nil {return}
	if result.owner != nil {
		owner := (^Check_Bundle)(result.owner)
		allocator := owner.allocator
		check_free(owner)
		free(owner, allocator)
	}
	result^ = {}
}
