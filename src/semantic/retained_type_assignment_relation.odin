package semantic

import "../target"

@(private="package")
Retained_Type_Assignment_Kind :: enum {
	Not_Assignable,
	Identity,
	Procedure,
	Cross_Pointer,
	Pointer_To_Raw,
	Numeric,
	Union,
}

@(private="package")
Retained_Type_Assignment :: struct {
	kind: Retained_Type_Assignment_Kind,
	variant: Type_ID,
	variant_conversion: Retained_Type_Assignment_Kind,
}

@(private="package", require_results)
retained_type_assignment_relation :: proc(artifact: Artifact, source, destination: Type_ID) -> (Retained_Type_Assignment, Error) {
	return retained_type_assignment_query(artifact, source, destination, true)
}

@(private="package", require_results)
retained_procedure_assignment_on_target :: proc(artifact: Artifact, source, destination: Type_ID, description: target.Description) -> (Retained_Type_Assignment, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	_, source_error := type_identity(artifact, source)
	if source_error != .None {return {}, source_error}
	_, destination_error := type_identity(artifact, destination)
	if destination_error != .None {return {}, destination_error}
	path: [65]Type_ID
	if !retained_type_proven(data, source, &path, 0) ||
	   !retained_type_proven(data, destination, &path, 0) {return {}, .Uncovered_Construct}
	from, from_error := retained_underlying_type(artifact, source)
	if from_error != .None {return {}, from_error}
	to, to_error := retained_underlying_type(artifact, destination)
	if to_error != .None {return {}, to_error}
	from_info, to_info := data.types[int(from) - 1], data.types[int(to) - 1]
	if from_info.kind != .Proc || to_info.kind != .Proc {return {}, .Uncovered_Construct}
	same, same_error := types_equal(artifact, source, destination)
	if same_error != .None {return {}, same_error}
	if same {return {kind = .Identity}, .None}
	assignable, assign_error := retained_type_proc_assignable(data, from_info, to_info, true, description)
	if assign_error != .None {return {}, assign_error}
	if assignable {return {kind = .Procedure}, .None}
	return {}, .None
}

@(private="package", require_results)
retained_type_assignment_query :: proc(artifact: Artifact, source, destination: Type_ID, classify: bool) -> (Retained_Type_Assignment, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	_, source_error := type_identity(artifact, source)
	if source_error != .None {return {}, source_error}
	_, destination_error := type_identity(artifact, destination)
	if destination_error != .None {return {}, destination_error}
	path: [65]Type_ID
	if !retained_type_proven(data, source, &path, 0) ||
	   !retained_type_proven(data, destination, &path, 0) {return {}, .Uncovered_Construct}
	return retained_type_assignment_proven(artifact, source, destination, classify, 0)
}

@(private="package", require_results)
retained_type_assignment_proven :: proc(artifact: Artifact, source, destination: Type_ID, classify: bool, depth: int) -> (Retained_Type_Assignment, Error) {
	if depth >= 64 {return {}, .Uncovered_Construct}
	equal, equal_error := types_equal(artifact, source, destination)
	if equal_error != .None {return {}, equal_error}
	if equal {return {kind = .Identity}, .None}
	data := (^Artifact_Data)(artifact)
	source_base, source_error := retained_underlying_type(artifact, source)
	if source_error != .None {return {}, source_error}
	destination_base, destination_error := retained_underlying_type(artifact, destination)
	if destination_error != .None {return {}, destination_error}
	from, to := data.types[int(source_base) - 1], data.types[int(destination_base) - 1]
	if to.kind == .Union {
		count := 0
		exact := Type_ID(0)
		only := Type_ID(0)
		procedure_match := false
		for symbol in data.symbols {
			if symbol.scope != to.members {continue}
			count += 1
			only = symbol.type
			matches, match_error := types_equal(artifact, source, symbol.type)
			if match_error != .None {return {}, match_error}
			if matches {
				// Assignability can be known without selecting a unique encoded variant.
				if !classify {return {kind = .Union}, .None}
				if exact != 0 {return {}, .Uncovered_Construct}
				exact = symbol.type
				continue
			}
			if exact != 0 || procedure_match {continue}
			variant_base, variant_error := retained_underlying_type(artifact, symbol.type)
			if variant_error != .None {return {}, variant_error}
			if from.kind == .Proc && data.types[int(variant_base) - 1].kind == .Proc {
				matches, match_error = types_equal(artifact, source_base, variant_base)
				if match_error != .None {return {}, match_error}
				if matches {
					if !classify {return {kind = .Union}, .None}
					procedure_match = true
				}
			}
		}
		if exact != 0 {return {kind = .Union, variant = exact, variant_conversion = .Identity}, .None}
		if !procedure_match {
			if from.kind == .Struct {return {}, .Uncovered_Construct}
			if from.kind == .Pointer || from.kind == .Multi_Pointer {
				element, element_error := retained_underlying_type(artifact, from.elem_a)
				if element_error != .None {return {}, element_error}
				if data.types[int(element) - 1].kind == .Struct {return {}, .Uncovered_Construct}
			}
		}
		if count == 1 {
			conversion, conversion_error := retained_type_assignment_proven(artifact, source, only, classify, depth + 1)
			if conversion_error != .None {return {}, conversion_error}
			if conversion.kind == .Not_Assignable {return {}, .None}
			if !classify {return {kind = .Union}, .None}
			if conversion.kind == .Union {return {}, .Uncovered_Construct}
			return {kind = .Union, variant = only, variant_conversion = conversion.kind}, .None
		}
		if !procedure_match {return {}, .None}
		selected := Retained_Type_Assignment{}
		for symbol in data.symbols {
			if symbol.scope != to.members {continue}
			variant_base, variant_error := retained_underlying_type(artifact, symbol.type)
			if variant_error != .None {return {}, variant_error}
			variant := data.types[int(variant_base) - 1]
			if variant.kind == .Basic && variant.basic.typed != .Any {continue}
			conversion, conversion_error := retained_type_assignment_proven(artifact, source, symbol.type, true, depth + 1)
			if conversion_error != .None {return {}, conversion_error}
			if conversion.kind == .Not_Assignable {continue}
			if conversion.kind == .Union || selected.variant != 0 {return {}, .Uncovered_Construct}
			selected = {kind = .Union, variant = symbol.type, variant_conversion = conversion.kind}
		}
		if selected.variant == 0 {return {}, .Uncovered_Construct}
		return selected, .None
	}
	if from.kind == .Proc && to.kind == .Proc {
		equal_base, base_error := types_equal(artifact, source_base, destination_base)
		if base_error != .None {return {}, base_error}
		if equal_base {return {kind = .Procedure}, .None}
		assignable, assign_error := retained_type_proc_assignable(data, from, to)
		if assign_error != .None {return {}, assign_error}
		if assignable {return {kind = .Procedure}, .None}
		return {}, .None
	}
	if (from.kind == .Pointer || from.kind == .Multi_Pointer) &&
	   (to.kind == .Pointer || to.kind == .Multi_Pointer) {
		equal_element, element_error := types_equal(artifact, from.elem_a, to.elem_a)
		if element_error != .None {return {}, element_error}
		if equal_element && from.kind != to.kind {return {kind = .Cross_Pointer}, .None}
		element, underlying_error := retained_underlying_type(artifact, from.elem_a)
		if underlying_error != .None {return {}, underlying_error}
		if data.types[int(element) - 1].kind == .Struct {return {}, .Uncovered_Construct}
		return {}, .None
	}
	if from.kind == .Pointer || from.kind == .Multi_Pointer || retained_legacy_basic(from) == .Rawptr {
		canonical, identity_error := type_identity(artifact, destination)
		if identity_error != .None {return {}, identity_error}
		actual := data.types[int(canonical) - 1]
		if actual.kind == .Raw_Pointer || actual.kind == .Basic && actual.basic.typed == .Rawptr {
			return {kind = .Pointer_To_Raw}, .None
		}
	}
	if from.kind == .Basic && to.kind == .Basic {
		matches := false
		#partial switch to.basic.typed {
		case .Complex32, .Quaternion64: matches = from.basic.typed == .F16
		case .Complex64, .Quaternion128: matches = from.basic.typed == .F32
		case .Complex128, .Quaternion256: matches = from.basic.typed == .F64
		case .Any: return {}, .Uncovered_Construct
		}
		if matches {return {kind = .Numeric}, .None}
		return {}, .None
	}
	return {}, .Uncovered_Construct
}
