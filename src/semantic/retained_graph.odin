package semantic

import "../source"
import "../syntax"
import "../target"
import "core:mem"

Retained_Program_File :: struct {
	package_index: int,
	snapshot: source.Snapshot,
	tree: syntax.Tree,
	declaration_capacity: int,
	number_reader: Number_Literal_Reader,
	text_reader: Text_Literal_Reader,
}

Retained_Program_Input :: struct {
	package_count: int,
	files: []Retained_Program_File,
	description: target.Description,
	options: Check_Options,
	scratch: mem.Allocator,
}

Retained_Program_Stage :: enum {
	Collection,
	Completeness,
}

Retained_Program_Result :: struct {
	stage: Retained_Program_Stage,
	first: source.Span,
	first_kind: syntax.Kind,
}

@(require_results)
retained_check_program :: proc(input: Retained_Program_Input) -> (Retained_Program_Result, Error) {
	if input.package_count <= 0 || len(input.files) == 0 {return {}, .Invalid_Value}
	if input.scratch.procedure == nil {return {}, .Invalid_Allocator}
	artifact, artifact_error := create_artifact(input.scratch)
	if artifact_error != .None {return {}, artifact_error}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, input.scratch)
	if checker_error != .None {return {}, checker_error}
	defer destroy_retained_checker(&checker)
	universe, universe_error := artifact_scope(artifact, 0, .Universe)
	if universe_error != .None {return {}, universe_error}
	if error := retained_initialize_universe(checker, universe, input.description, input.options); error != .None {
		return {}, error
	}
	packages := make([]Scope_ID, input.package_count, input.scratch)
	defer if packages != nil {delete(packages, input.scratch)}
	if len(packages) != input.package_count {return {}, .Allocation_Failed}
	for &scope in packages {
		scope_error: Error
		scope, scope_error = artifact_scope(artifact, universe, .Package)
		if scope_error != .None {return {}, scope_error}
	}
	for file in input.files {
		if file.package_index < 0 || file.package_index >= len(packages) || file.declaration_capacity < 0 {
			return {}, .Invalid_Value
		}
		file_scope, scope_error := artifact_scope(artifact, packages[file.package_index], .File)
		if scope_error != .None {return {}, scope_error}
		declarations := make([]Collected_Declaration, file.declaration_capacity, input.scratch)
		if len(declarations) != file.declaration_capacity {return {}, .Allocation_Failed}
		collected, collection_error := collect_retained_pending_file_declarations(
			artifact, packages[file.package_index], file_scope, file.snapshot, file.tree, declarations, file.text_reader,
		)
		if declarations != nil {delete(declarations, input.scratch)}
		if collection_error != .None {return {}, collection_error}
		first: syntax.Node_Ref
		first_kind: syntax.Kind
		for count, kind in collected.uncovered_kinds {
			if count == 0 || syntax.Kind(kind) == .Expression_Statement {continue}
			candidate := collected.uncovered_first[kind]
			if first.id == 0 || candidate.span.start < first.span.start {
				first = candidate
				first_kind = syntax.Kind(kind)
			}
		}
		if first.id != 0 {
			return {.Collection, first.span, first_kind}, .Uncovered_Construct
		}
	}
	root, root_error := syntax.node(input.files[0].tree, 1)
	if root_error != .None {return {}, .Invalid_Value}
	return {.Completeness, root.span, root.kind}, .Uncovered_Construct
}
