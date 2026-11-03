package semantic

import "../syntax"

@(private="package")
retained_stmt_empty :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {
	child, error := syntax.first_child(input.tree, input.node)
	if error != .None || child != 0 {return .Invalid_Value}
	return .None
}
