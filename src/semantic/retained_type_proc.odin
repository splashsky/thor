package semantic

import "../source"

@(private="package")
Retained_Proc_Optional :: enum {
	None,
	Boolean,
	Allocator_Error,
	Both,
}

@(private="package", require_results)
retained_proc_add :: proc(artifact: Artifact, params, results: Scope_ID, result: bool, name: string, value_type: Type_ID, span: source.Span, any_int := false, no_alias := false) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if params == 0 || results == 0 || params == results ||
	   u64(params) > u64(len(data.scopes)) || u64(results) > u64(len(data.scopes)) ||
	   data.scopes[int(params) - 1].kind != .Block || data.scopes[int(results) - 1].kind != .Block {
		return .Invalid_Scope
	}
	if value_type == 0 || u64(value_type) > u64(len(data.types)) {return .Invalid_Type}
	if any_int {
		if result {return .Invalid_Value}
		valid, valid_error := is_any_int_parameter_type(artifact, value_type)
		if valid_error != .None {return valid_error}
		if !valid {return .Invalid_Type}
	}
	if no_alias {
		if result {return .Invalid_Value}
		valid, valid_error := is_no_alias_parameter_type(artifact, value_type)
		if valid_error != .None {return valid_error}
		if !valid {return .Invalid_Type}
	}
	for info in data.types {
		if info.members == params || info.members == results || info.params == params ||
		   info.params == results || info.results == params || info.results == results {
			return .Invalid_Scope
		}
	}
	if len(name) != 0 && !is_blank(name) {
		for scope in ([2]Scope_ID{params, results}) {
			for symbol_id := data.scope_last_symbol[int(scope) - 1]; symbol_id != 0; {
				index := int(symbol_id) - 1
				if member_name(data, data.symbols[index]) == name {return .Invalid_Value}
				symbol_id = data.previous_symbol[index]
			}
		}
	}
	scope := results if result else params
	name_copy: []u8
	if len(name) > 0 {
		name_copy = make([]u8, len(name), data.allocator)
		if name_copy == nil {return .Allocation_Failed}
		copy(name_copy, name)
	}
	defer if name_copy != nil {delete(name_copy, data.allocator)}
	symbol, symbol_error := artifact_symbol(artifact, string(name_copy), scope, .Variable, value_type, false, span)
	if symbol_error != .None {return symbol_error}
	if any_int {
		if mark_error := artifact_mark_parameter_any_int(artifact, symbol); mark_error != .None {return mark_error}
	}
	if no_alias {return artifact_mark_parameter_no_alias(artifact, symbol)}
	return .None
}

@(private="package", require_results)
retained_proc_type :: proc(artifact: Artifact, params, results: Scope_ID, convention: string, variadic_index := -1, c_vararg := false, diverging := false, optional := Retained_Proc_Optional.None, allocator_error_type := Type_ID(0)) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if params == 0 || results == 0 || params == results ||
	   u64(params) > u64(len(data.scopes)) || u64(results) > u64(len(data.scopes)) ||
	   data.scopes[int(params) - 1].kind != .Block || data.scopes[int(results) - 1].kind != .Block {
		return 0, .Invalid_Scope
	}
	normalized := ""
	switch convention {
	case "", "odin":
	case "contextless": normalized = "contextless"
	case "c", "cdecl": normalized = "cdecl"
	case "std", "stdcall": normalized = "stdcall"
	case "fast", "fastcall": normalized = "fastcall"
	case "none", "naked", "win64", "sysv", "preserve/none", "preserve/most", "preserve/all":
		normalized = convention
	case: return 0, .Invalid_Value
	}
	for info in data.types {
		if info.members == params || info.members == results || info.params == params ||
		   info.params == results || info.results == params || info.results == results {
			return 0, .Invalid_Scope
		}
	}
	parameter_count := 0
	result_count := 0
	second_result := Type_ID(0)
	variadic_type := Type_ID(0)
	for symbol, symbol_index in data.symbols {
		if symbol.scope != params && symbol.scope != results {continue}
		if symbol.kind != .Variable || symbol.type == 0 || u64(symbol.type) > u64(len(data.types)) {
			return 0, .Invalid_Scope
		}
		if symbol.scope == params {
			if variadic_index >= 0 && parameter_count > variadic_index {
				_, _, found, default_error := parameter_default_value(artifact, Symbol_ID(symbol_index + 1))
				if default_error != .None {return 0, default_error}
				if !found {return 0, .Invalid_Value}
			}
			if parameter_count == variadic_index {variadic_type = symbol.type}
			parameter_count += 1
		} else {
			result_count += 1
			if result_count == 2 {second_result = symbol.type}
		}
	}
	if diverging && result_count != 0 {return 0, .Invalid_Value}
	switch optional {
	case .None:
		if allocator_error_type != 0 {return 0, .Invalid_Value}
	case .Boolean:
		if allocator_error_type != 0 || result_count != 2 {return 0, .Invalid_Value}
		base, base_error := retained_underlying_type(artifact, second_result)
		if base_error != .None {return 0, base_error}
		basic := retained_legacy_basic(data.types[int(base) - 1])
		#partial switch basic {
		case .Bool, .B8, .B16, .B32, .B64:
		case: return 0, .Invalid_Value
		}
	case .Allocator_Error:
		if allocator_error_type == 0 || result_count != 2 {return 0, .Invalid_Value}
		path: [65]Type_ID
		if !retained_type_proven(data, allocator_error_type, &path, 0) {return 0, .Uncovered_Construct}
		equal, equal_error := types_equal(artifact, second_result, allocator_error_type)
		if equal_error != .None {return 0, equal_error}
		if !equal {return 0, .Invalid_Value}
	case .Both:
		return 0, .Invalid_Value
	}
	if variadic_index < -1 || c_vararg && variadic_index < 0 {return 0, .Invalid_Value}
	if variadic_index >= 0 {
		if variadic_index >= parameter_count || variadic_type == 0 ||
		   data.types[int(variadic_type) - 1].kind != .Slice {return 0, .Invalid_Value}
		if c_vararg && variadic_index != parameter_count - 1 {return 0, .Invalid_Value}
		if c_vararg && (normalized == "" || normalized == "contextless") {return 0, .Invalid_Value}
	}
	result_type, result_error := retained_proc_results_type(data, results)
	if result_error != .None {return 0, result_error}
	id, proc_error := artifact_proc(artifact, params, results, normalized)
	if proc_error != .None {return 0, proc_error}
	data.types[int(id) - 1].retained_proc = true
	data.types[int(id) - 1].retained_proc_diverging = diverging
	data.types[int(id) - 1].retained_proc_optional = optional != .None
	data.types[int(id) - 1].elem_a = result_type
	if variadic_index >= 0 {
		data.types[int(id) - 1].retained_proc_variadic = true
		data.types[int(id) - 1].retained_proc_variadic_index = u32(variadic_index)
		data.types[int(id) - 1].retained_proc_c_vararg = c_vararg
	}
	return id, .None
}

@(private="package", require_results)
retained_proc_diverges :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	base, base_error := retained_underlying_type(artifact, type)
	if base_error != .None {return false, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc {return false, .Invalid_Kind}
	return info.retained_proc_diverging, .None
}

@(private="package", require_results)
retained_proc_is_optional :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	base, base_error := retained_underlying_type(artifact, type)
	if base_error != .None {return false, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc {return false, .Invalid_Kind}
	return info.retained_proc_optional, .None
}

@(private="package", require_results)
retained_proc_results_type :: proc(data: ^Artifact_Data, results: Scope_ID) -> (Type_ID, Error) {
	count := 0
	for symbol_id := data.scope_last_symbol[int(results) - 1]; symbol_id != 0; {
		count += 1
		symbol_id = data.previous_symbol[int(symbol_id) - 1]
	}
	if count == 0 {return 0, .None}
	if count == 1 {
		return data.symbols[int(data.scope_last_symbol[int(results) - 1]) - 1].type, .None
	}
	elements, allocation_error := make([]Tuple_Element, count, data.allocator)
	if allocation_error != nil {return 0, .Allocation_Failed}
	defer delete(elements, data.allocator)
	index := count
	for symbol_id := data.scope_last_symbol[int(results) - 1]; symbol_id != 0; {
		symbol := data.symbols[int(symbol_id) - 1]
		index -= 1
		elements[index] = {symbol.type, member_name(data, symbol)}
		symbol_id = data.previous_symbol[int(symbol_id) - 1]
	}
	return artifact_tuple(Artifact(data), elements)
}

@(require_results)
procedure_result_type :: proc(artifact: Artifact, type: Type_ID) -> (Type_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	base, base_error := retained_underlying_type(artifact, type)
	if base_error != .None {return 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc {return 0, .Invalid_Kind}
	return info.elem_a, .None
}

@(require_results)
procedure_variadic :: proc(artifact: Artifact, type: Type_ID) -> (Procedure_Variadic, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	base, base_error := retained_underlying_type(artifact, type)
	if base_error != .None {return {}, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc {return {}, .Invalid_Kind}
	result := Procedure_Variadic{variadic = info.retained_proc_variadic, c_vararg = info.retained_proc_c_vararg, index = -1}
	if info.retained_proc_variadic {result.index = int(info.retained_proc_variadic_index)}
	return result, .None
}

@(private="package", require_results)
retained_proc_scope_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Scope_ID, shape: bool) -> bool {
	ai, bi := 0, 0
	for {
		for ai < len(data.symbols) && data.symbols[ai].scope != a {ai += 1}
		for bi < len(data.symbols) && data.symbols[bi].scope != b {bi += 1}
		if ai == len(data.symbols) || bi == len(data.symbols) {
			return ai == len(data.symbols) && bi == len(data.symbols)
		}
		left, right := data.symbols[ai], data.symbols[bi]
		if left.kind != right.kind {return false}
		if shape {
			if !shape_equal(data, left.type, right.type) {return false}
		} else if !operands_equal(data, left.type, right.type) {
			return false
		}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_proc_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Type_Info) -> bool {
	if !a.retained_proc || !b.retained_proc {return false}
	if a.retained_proc_variadic != b.retained_proc_variadic || a.retained_proc_c_vararg != b.retained_proc_c_vararg ||
	   a.retained_proc_diverging != b.retained_proc_diverging || a.retained_proc_optional != b.retained_proc_optional {return false}
	a_conv, a_ok := conv_canonical(data, a.conv_off, a.conv_len)
	b_conv, b_ok := conv_canonical(data, b.conv_off, b.conv_len)
	if !a_ok || !b_ok || a_conv != b_conv {return false}
	return retained_proc_scope_equal(data, a.params, b.params, false) &&
	       retained_proc_scope_equal(data, a.results, b.results, false)
}
