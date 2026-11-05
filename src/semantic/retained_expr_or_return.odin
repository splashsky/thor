package semantic

@(private="package")
retained_expr_or_return :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	return retained_optional_exit_expression(input, report)
}
