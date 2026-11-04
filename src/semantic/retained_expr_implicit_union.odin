package semantic

import "../syntax"

@(private="package")
retained_implicit_union_selector :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, union_type: Type_ID, info: Type_Info, spelling: string) -> (Retained_Operand, Error) {
	match, error := retained_implicit_union_match(input, report, union_type, info, spelling, 0)
	if error != .None {return {}, error}
	if match == 0 {return retained_expr_uncovered(input, report)}
	return retained_enum_selector(input, report, node, match, spelling)
}

@(private="package")
retained_implicit_union_match :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, union_type: Type_ID, info: Type_Info, spelling: string, depth: int) -> (Type_ID, Error) {
	if depth >= 64 {return 0, retained_uncovered_node(input, report)}
	if !info.retained_union || info.members == 0 {return 0, retained_uncovered_node(input, report)}
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return 0, error}
	if _, attached := find_policy(data, union_type); attached {return 0, retained_uncovered_node(input, report)}
	match: Type_ID
	matches := 0
	for variant in data.symbols {
		if variant.scope != info.members {continue}
		if variant.kind != .Variable || variant.type == 0 || member_name(data, variant) != "" {
			return 0, retained_uncovered_node(input, report)
		}
		base, base_error := retained_selector_underlying(input, report, variant.type)
		if base_error != .None {return 0, base_error}
		variant_info, info_error := type_info(checker.artifact, base)
		if info_error != .None {return 0, info_error}
		candidate: Type_ID
		#partial switch variant_info.kind {
		case .Enum:
			if !variant_info.retained_enum || !variant_info.enum_complete {
				return 0, retained_uncovered_node(input, report)
			}
			_, member_error := retained_enum_member(checker.artifact, variant.type, spelling)
			if member_error == .Unresolved {continue}
			if member_error != .None {return 0, member_error}
			candidate = variant.type
		case .Union:
			candidate, error = retained_implicit_union_match(input, report, base, variant_info, spelling, depth + 1)
			if error != .None {return 0, error}
		case .Invalid, .Void, .Alias, .Distinct, .Poly:
			return 0, retained_uncovered_node(input, report)
		case:
		}
		if candidate != 0 {
			match = candidate
			matches += 1
		}
	}
	if matches != 1 {return 0, .None}
	return match, .None
}
