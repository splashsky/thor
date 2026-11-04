package semantic

import "../syntax"

@(private="package")
retained_implicit_union_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, union_type: Type_ID, info: Type_Info, spelling: string) -> (Retained_Operand, Error) {
	if !info.retained_union || info.members == 0 {return retained_expr_uncovered(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return {}, error}
	if _, attached := find_policy(data, union_type); attached {return retained_expr_uncovered(input, report)}
	match: Type_ID
	for variant in data.symbols {
		if variant.scope != info.members {continue}
		if variant.kind != .Variable || variant.type == 0 || member_name(data, variant) != "" {
			return retained_expr_uncovered(input, report)
		}
		base, base_error := retained_selector_underlying(input, report, variant.type)
		if base_error != .None {return {}, base_error}
		variant_info, info_error := type_info(checker.artifact, base)
		if info_error != .None {return {}, info_error}
		#partial switch variant_info.kind {
		case .Enum:
			if !variant_info.retained_enum || !variant_info.enum_complete {
				return retained_expr_uncovered(input, report)
			}
			_, member_error := retained_enum_member(checker.artifact, variant.type, spelling)
			if member_error == .Unresolved {continue}
			if member_error != .None {return {}, member_error}
			if match != 0 {return retained_expr_uncovered(input, report)}
			match = variant.type
		case .Invalid, .Void, .Alias, .Distinct, .Union, .Poly:
			return retained_expr_uncovered(input, report)
		case:
		}
	}
	if match == 0 {return retained_expr_uncovered(input, report)}
	return retained_enum_selector(input, report, node, match, spelling)
}
