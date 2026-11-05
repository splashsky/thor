package semantic

@(private="package", require_results)
retained_generic_group_member_template :: proc(input: Retained_Check_Input, member: Symbol_ID) -> (Retained_Generic_Group_Template, bool, bool, Error) {
	template, simple, error := retained_generic_group_template(input, member)
	if error == .Uncovered_Construct || error == .Unresolved {error = .None}
	if error != .None {return {}, false, false, error}
	if simple {return template, true, true, .None}
	proven, proof_error := retained_prove_generic_procedure(input, member)
	return {}, false, proven, proof_error
}

@(private="package", require_results)
retained_generic_group_resolved_member :: proc(checker: Retained_Checker, symbol: Symbol_ID) -> (Retained_Operand, Error) {
	operand, error := retained_resolved_entity(checker, symbol)
	if error != .Unresolved {return operand, error}
	data := (^Retained_Checker_Data)(checker)
	entry, found, entry_error := retained_generic_declaration(data, symbol)
	if entry_error != .None {return {}, entry_error}
	if !found || entry.state != .Resolved || entry.attribute_errors || entry.variable {return {}, .Unresolved}
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	info := artifact.symbols[int(symbol) - 1]
	if info.kind != .Procedure || entry.operand.mode != .Value ||
	   entry.operand.symbol != symbol || entry.operand.type == 0 || info.type != entry.operand.type {
		return {}, .Unresolved
	}
	return entry.operand, .None
}

@(private="package", require_results)
retained_generic_group_signature :: proc(input: Retained_Check_Input, signature: Type_ID) -> (Type_Info, Error) {
	checker := (^Retained_Checker_Data)(input.checker)
	data, error := artifact_data(checker.artifact)
	if error != .None {return {}, error}
	base, base_error := type_identity(checker.artifact, signature)
	if base_error != .None {return {}, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc || info.retained_proc_variadic ||
	   info.retained_proc_optional || info.retained_proc_diverging {return {}, .Uncovered_Construct}
	for feature in data.proc_target_features {
		if feature.procedure == base {return {}, .Uncovered_Construct}
	}
	supported, signature_error := retained_call_signature_supported(input, info.params, info.results, true)
	if signature_error != .None {return {}, signature_error}
	if !supported {return {}, .Uncovered_Construct}
	path: [65]Type_ID
	if !retained_type_proven(data, base, &path, 0) {return {}, .Uncovered_Construct}
	_, obligations_known := retained_generic_self_cycle(input, data, base, 0, &path, 0)
	if !obligations_known {return {}, .Uncovered_Construct}
	for parameter in data.symbols {
		if parameter.scope != info.params {continue}
		basic, basic_error := retained_basic_info(checker.artifact, parameter.type)
		class, class_error := retained_value_class(checker.artifact, parameter.type)
		if basic_error == .Invalid_Kind || class_error == .Invalid_Kind {return {}, .Uncovered_Construct}
		if basic_error != .None {return {}, basic_error}
		if class_error != .None {return {}, class_error}
		if basic.untyped != .Invalid || (class != .Bool && class != .Integer && class != .Float) {
			return {}, .Uncovered_Construct
		}
	}
	return info, .None
}

@(private="package", require_results)
retained_generic_group_distinct :: proc(artifact: Artifact, first, second: Type_Info) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	a, b := 0, 0
	for parameter in data.symbols {
		if parameter.scope == first.params {a += 1}
		if parameter.scope == second.params {b += 1}
	}
	if a != b {return true, .None}
	left, right := 0, 0
	for _ in 0..<a {
		for left < len(data.symbols) && data.symbols[left].scope != first.params {left += 1}
		for right < len(data.symbols) && data.symbols[right].scope != second.params {right += 1}
		if left >= len(data.symbols) || right >= len(data.symbols) {return false, .Invalid_Value}
		equal, equal_error := types_equal(artifact, data.symbols[left].type, data.symbols[right].type)
		if equal_error != .None {return false, equal_error}
		if !equal {return true, .None}
		left += 1
		right += 1
	}
	return false, .None
}

@(private="package", require_results)
retained_generic_group_declare :: proc(input: Retained_Check_Input, members: []Symbol_ID) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	owner := input.retention_owner
	if owner == 0 || u64(owner) > u64(len(artifact.symbols)) ||
	   artifact.symbols[int(owner) - 1].kind != .Constant || len(members) == 0 {
		return {}, .Uncovered_Construct
	}
	for entry in artifact.group_members {
		if entry.group == owner {return {}, .Invalid_Value}
	}
	for member, index in members {
		for earlier in members[:index] {
			if member == earlier {return {}, .Uncovered_Construct}
		}
		operand, operand_error := retained_generic_group_resolved_member(input.checker, member)
		if operand_error == .Unresolved {
			template, simple, generic, generic_error := retained_generic_group_member_template(input, member)
			if generic_error != .None {return {}, generic_error}
			if !generic {return {}, .Uncovered_Construct}
			for earlier in members[:index] {
				_, earlier_error := retained_generic_group_resolved_member(input.checker, earlier)
				if earlier_error == .None {continue}
				if earlier_error != .Unresolved {return {}, earlier_error}
				previous, previous_simple, known, previous_error := retained_generic_group_member_template(input, earlier)
				if previous_error != .None {return {}, previous_error}
				if !known {return {}, .Uncovered_Construct}
				if !simple || !previous_simple {
					different, distinct_error := retained_generic_group_pattern_distinct(input, member, earlier)
					if distinct_error != .None {return {}, distinct_error}
					if !different {return {}, .Uncovered_Construct}
					continue
				}
				if previous.count != template.count {continue}
				different := false
				for parameter in 0..<template.count {
					polymorphic := template.polymorphic_names[parameter] != ""
					if polymorphic != (previous.polymorphic_names[parameter] != "") {different = true; break}
					if polymorphic {continue}
					equal, equal_error := types_equal(data.artifact, template.parameters[parameter], previous.parameters[parameter])
					if equal_error != .None {return {}, equal_error}
					if !equal {different = true; break}
				}
				if !different {return {}, .Uncovered_Construct}
			}
			continue
		}
		if operand_error != .None {return {}, operand_error}
		if operand.mode != .Value || artifact.symbols[int(member) - 1].kind != .Procedure {return {}, .Uncovered_Construct}
		signature, signature_error := retained_generic_group_signature(input, operand.type)
		if signature_error != .None {return {}, signature_error}
		for earlier in members[:index] {
			previous, previous_error := retained_generic_group_resolved_member(input.checker, earlier)
			if previous_error == .Unresolved {
				_, _, generic, generic_error := retained_generic_group_member_template(input, earlier)
				if generic_error != .None {return {}, generic_error}
				if generic {continue}
				return {}, .Uncovered_Construct
			}
			if previous_error != .None {return {}, previous_error}
			previous_signature, previous_signature_error := retained_generic_group_signature(input, previous.type)
			if previous_signature_error != .None {return {}, previous_signature_error}
			different, distinct_error := retained_generic_group_distinct(data.artifact, signature, previous_signature)
			if distinct_error != .None {return {}, distinct_error}
			if !different {return {}, .Uncovered_Construct}
		}
	}
	if len(members) > max(int) - len(artifact.group_members) ||
	   u64(len(members)) + u64(len(artifact.group_members)) > u64(max(u32)) {return {}, .Too_Large}
	if reserve(&artifact.group_members, len(artifact.group_members) + len(members)) != nil {return {}, .Allocation_Failed}
	if kind_error := artifact_assign_symbol_kind(data.artifact, owner, .Procedure_Group); kind_error != .None {
		return {}, kind_error
	}
	start := len(artifact.group_members)
	for member in members {
		if add_error := artifact_proc_group_member(data.artifact, owner, member); add_error != .None {
			resize(&artifact.group_members, start)
			_ = artifact_assign_symbol_kind(data.artifact, owner, .Constant)
			return {}, add_error
		}
	}
	return {mode = .Procedure_Group, symbol = owner}, .None
}
