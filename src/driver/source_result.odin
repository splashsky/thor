package driver

import "core:mem"

import "../diagnostic"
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

@(require_results)
compose_source :: proc(name, text: string, allocator: mem.Allocator, config: Build_Config, package_suffix := "") -> Source_Result {
	owner, err := new(Check_Bundle, allocator)
	if err != nil || owner == nil {return Source_Result{tool_failure = "allocate"}}
	owner^ = check_text(name, text, allocator, config, package_suffix)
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
