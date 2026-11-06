package semantic

import "../syntax"

@(private="package", require_results)
retained_superset_enum_count :: proc(data: ^Artifact_Data, owner: Type_ID) -> (int, bool, Error) {
	info := data.types[int(owner) - 1]
	count := 0
	for row in data.enum_values {
		if row.owner != owner {continue}
		if row.symbol == 0 || u64(row.symbol) > u64(len(data.symbols)) ||
		   row.value == 0 || u64(row.value) > u64(len(data.constants)) {return 0, false, .Invalid_Value}
		symbol := data.symbols[int(row.symbol) - 1]
		if symbol.scope != info.members || symbol.kind != .Constant ||
		   data.constants[int(row.value) - 1].kind != .Integer {return 0, false, .Invalid_Value}
		if member_name(data, symbol) == "" {return 0, false, .None}
		count += 1
	}
	return count, u64(count) == u64(info.enum_next_index), .None
}

@(private="package", require_results)
retained_superset_enum :: proc(input: Retained_Check_Input, data: ^Artifact_Data, super, sub: Type_ID) -> (bool, bool, Error) {
	super_info, sub_info := data.types[int(super) - 1], data.types[int(sub) - 1]
	super_count, super_known, super_error := retained_superset_enum_count(data, super)
	sub_count, sub_known, sub_error := retained_superset_enum_count(data, sub)
	if super_error != .None {return false, false, super_error}
	if sub_error != .None {return false, false, sub_error}
	if !super_known || !sub_known {return false, false, .None}
	if sub_count > super_count {return false, true, .None}
	super_base, super_base_error := retained_underlying_type(Artifact(data), super_info.elem_a)
	sub_base, sub_base_error := retained_underlying_type(Artifact(data), sub_info.elem_a)
	if super_base_error != .None {return false, false, super_base_error}
	if sub_base_error != .None {return false, false, sub_base_error}
	equal, equal_error := types_equal(Artifact(data), super_base, sub_base)
	if equal_error != .None {return false, false, equal_error}
	if !equal {return false, true, .None}
	for row in data.enum_values {
		if row.owner != sub {continue}
		name := member_name(data, data.symbols[int(row.symbol) - 1])
		symbol := scope_member(data, super_info.members, name, false)
		if symbol == 0 {return false, true, .None}
		previous := Constant_ID(0)
		for candidate in data.enum_values {
			if candidate.owner == super && candidate.symbol == symbol {
				previous = candidate.value
				break
			}
		}
		if previous == 0 {return false, false, .Invalid_Value}
		left, left_error := constant_text(Artifact(data), previous)
		right, right_error := constant_text(Artifact(data), row.value)
		if left_error != .None {return false, false, left_error}
		if right_error != .None {return false, false, right_error}
		order, compare_error := const_cmp(left, right, input.scratch)
		if compare_error != .None {return false, false, compare_error}
		if order != 0 {return false, true, .None}
	}
	return true, true, .None
}

@(private="package", require_results)
retained_superset_union :: proc(data: ^Artifact_Data, super, sub: Type_Info) -> (bool, Error) {
	if super.retained_union_nil != sub.retained_union_nil {return false, .None}
	super_count, sub_count := 0, 0
	for symbol := data.scope_last_symbol[int(super.members) - 1]; symbol != 0; {
		super_count += 1
		symbol = data.previous_symbol[int(symbol) - 1]
	}
	for symbol := data.scope_last_symbol[int(sub.members) - 1]; symbol != 0; {
		sub_count += 1
		symbol = data.previous_symbol[int(symbol) - 1]
	}
	if sub_count > super_count {return false, .None}
	left := data.scope_last_symbol[int(super.members) - 1]
	right := data.scope_last_symbol[int(sub.members) - 1]
	for _ in 0..<(super_count - sub_count) {left = data.previous_symbol[int(left) - 1]}
	for right != 0 {
		equal, error := types_equal(Artifact(data), data.symbols[int(left) - 1].type, data.symbols[int(right) - 1].type)
		if error != .None {return false, error}
		if !equal {return false, .None}
		left = data.previous_symbol[int(left) - 1]
		right = data.previous_symbol[int(right) - 1]
	}
	return true, .None
}

@(private="package")
retained_builtin_type_superset :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	super, super_error := retained_builtin_type_argument(input, id, report, first)
	if super_error != .None {return {}, super_error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	sub, sub_error := retained_builtin_type_argument(input, id, report, second)
	if sub_error != .None {return {}, sub_error}
	checker := (^Retained_Checker_Data)(input.checker)
	data, data_error := artifact_data(checker.artifact)
	if data_error != .None {return {}, data_error}
	path: [65]Type_ID
	if !retained_type_proven(data, super, &path, 0) || !retained_type_proven(data, sub, &path, 0) {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	super_base, super_base_error := retained_underlying_type(checker.artifact, super)
	sub_base, sub_base_error := retained_underlying_type(checker.artifact, sub)
	if super_base_error != .None {return {}, super_base_error}
	if sub_base_error != .None {return {}, sub_base_error}
	super_info, sub_info := data.types[int(super_base) - 1], data.types[int(sub_base) - 1]
	if super_base != sub_base && super_info.kind == .Enum && sub_info.kind == .Enum {
		_, super_known, super_count_error := retained_superset_enum_count(data, super_base)
		_, sub_known, sub_count_error := retained_superset_enum_count(data, sub_base)
		if super_count_error != .None {return {}, super_count_error}
		if sub_count_error != .None {return {}, sub_count_error}
		if !super_known || !sub_known {return {}, retained_uncovered_builtin(input, id, report)}
	}
	equal, equal_error := types_equal(checker.artifact, super, sub)
	if equal_error != .None {return {}, equal_error}
	if equal {return retained_builtin_boolean(input, node, true)}
	equal, equal_error = types_equal(checker.artifact, super_base, sub_base)
	if equal_error != .None {return {}, equal_error}
	if equal {return retained_builtin_boolean(input, node, true)}
	if super_info.kind != sub_info.kind {return {}, retained_uncovered_builtin(input, id, report)}
	answer, known: bool
	if super_info.kind == .Enum {
		answer, known, equal_error = retained_superset_enum(input, data, super_base, sub_base)
	} else if super_info.kind == .Union {
		answer, equal_error = retained_superset_union(data, super_info, sub_info)
		known = true
	}
	if equal_error != .None {return {}, equal_error}
	if !known {return {}, retained_uncovered_builtin(input, id, report)}
	return retained_builtin_boolean(input, node, answer)
}
