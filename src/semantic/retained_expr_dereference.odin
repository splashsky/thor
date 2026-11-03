package semantic
@(private="package")
retained_expr_dereference :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {return retained_expr_uncovered(input, report)}
