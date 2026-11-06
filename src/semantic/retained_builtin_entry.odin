package semantic

import "../source"
import "../syntax"

@(private="package")
retained_builtin_entry_point :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node) -> (Retained_Operand, Error) {
	if !input.entry_point_known {return {}, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if input.entry_point != 0 {
		if u64(input.entry_point) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
		if artifact.symbols[int(input.entry_point) - 1].kind != .Procedure {return {}, .Invalid_Kind}
		if error := retained_reference_dependency(input, input.entry_point, node.span); error != .None {return {}, error}
	} else {
		if input.runtime_scope == 0 || u64(input.runtime_scope) > u64(len(artifact.scopes)) ||
		   artifact.scopes[int(input.runtime_scope) - 1].kind != .Package {return {}, retained_uncovered_builtin(input, id, report)}
		scope := input.scope
		enclosing: Scope_ID
		for _ in 0..<len(artifact.scopes) {
			if scope == 0 {break}
			if u64(scope) > u64(len(artifact.scopes)) {return {}, .Invalid_Scope}
			current := artifact.scopes[int(scope) - 1]
			if current.kind == .Package {enclosing = scope; break}
			scope = current.parent
		}
		if enclosing == 0 {return {}, retained_uncovered_builtin(input, id, report)}
		if enclosing != input.runtime_scope {
			if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
			if data.entry_point_uses == nil {
				uses, allocation_error := make([dynamic]source.Span, 0, 0, data.allocator)
				if allocation_error != nil {return {}, .Allocation_Failed}
				data.entry_point_uses = uses
			}
			if len(data.entry_point_uses) == max(int) {return {}, .Too_Large}
			if reserve(&data.entry_point_uses, len(data.entry_point_uses) + 1) != nil {return {}, .Allocation_Failed}
			append(&data.entry_point_uses, node.span)
		}
	}
	return {mode = .No_Value, provenance = {input.node, node.span}}, .None
}
