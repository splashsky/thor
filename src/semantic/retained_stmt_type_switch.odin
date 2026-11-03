package semantic
@(private="package")
retained_stmt_type_switch :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> Error {return retained_uncovered_node(input, report)}
