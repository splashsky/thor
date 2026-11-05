package semantic

import "../diagnostic"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_map_invalid_key :: proc(input: Retained_Check_Input, key, value: Type_ID, report: ^Uncovered_Report) -> (Type_ID, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data := (^Artifact_Data)(checker.artifact)
	path: [65]Type_ID
	if input.diagnostics == nil || !retained_type_proven(data, key, &path, 0) ||
	   !retained_type_proven(data, value, &path, 0) {
		return 0, retained_uncovered_node(input, report)
	}
	comparable, comparable_error := retained_type_comparable(checker.artifact, key)
	if comparable_error == .Uncovered_Construct {return 0, retained_uncovered_node(input, report)}
	if comparable_error != .None {return 0, comparable_error}
	if comparable {return 0, retained_uncovered_node(input, report)}
	size, _, extent_error := retained_type_extent(checker.artifact, key, input.description)
	if extent_error == .Invalid_Kind || extent_error == .Invalid_Type ||
	   extent_error == .Overflow || extent_error == .Dangling_Reference {
		return 0, retained_uncovered_node(input, report)
	}
	if extent_error != .None {return 0, extent_error}
	if size == 0 {return 0, retained_uncovered_node(input, report)}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	spelling, ok := render_deref_type(checker.artifact, key, input.description, mem.dynamic_arena_allocator(&arena))
	if !ok {return 0, retained_uncovered_node(input, report)}
	prefix := "Invalid type of a key for a map, got '"
	if len(spelling) > max(int) - len(prefix) - 1 {return 0, .Too_Large}
	message := make([]u8, len(prefix) + len(spelling) + 1, input.scratch)
	if message == nil {return 0, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], spelling)
	at += copy(message[at:], "'")
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return 0, .Invalid_Value}
	record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM069", severity = .Error, primary = node.span, message = string(message[:at]),
	})
	if record_error != .None {return 0, record_error}
	result, result_error := artifact_map(checker.artifact, key, value)
	if result_error != .None {return 0, result_error}
	data.types[int(result) - 1].retained_invalid_map_key = true
	return result, .None
}
