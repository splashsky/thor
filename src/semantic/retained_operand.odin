package semantic

import "../diagnostic"
import "../syntax"
import "../target"
import "core:mem"

@(private="package")
Retained_Value_Class :: enum {
	Bool,
	Integer,
	Float,
	Complex,
	Quaternion,
	String,
	Pointer,
}

@(private="package", require_results)
retained_operand_nonconstant :: proc(input: Retained_Check_Input, operand: Retained_Operand, expected: syntax.Node_ID) -> (bool, Error) {
	node, node_error := syntax.node(input.tree, expected)
	if node_error != .None {return false, .Invalid_Value}
	if operand.provenance != (syntax.Node_Ref{expected, node.span}) {return false, .None}
	if operand.mode == .Variable || operand.mode == .Context {return true, .None}
	if operand.mode != .Value {return false, .None}
	if operand.call_falls_through {return true, .None}
	if operand.nonconstant_origin == 0 {return false, .None}
	unwrapped, _, error := retained_builtin_unparen(input.tree, expected)
	if error != .None {return false, error}
	return unwrapped == operand.nonconstant_origin, .None
}

@(private="package", require_results)
retained_operand_is_tuple :: proc(artifact: Artifact, operand: Retained_Operand) -> (bool, Error) {
	if operand.type == 0 {return false, .None}
	info, error := type_info(artifact, operand.type)
	if error != .None {return false, error}
	return info.kind == .Tuple, .None
}

@(private="package")
retained_basic_spelling :: proc "contextless" (basic: Retained_Basic) -> string {
	#partial switch basic.untyped {
	case .Bool: return "untyped bool"
	case .Integer: return "untyped integer"
	case .Float: return "untyped float"
	case .Complex: return "untyped complex"
	case .Quaternion: return "untyped quaternion"
	case .String: return "untyped string"
	case .Rune: return "untyped rune"
	case .Nil: return "untyped nil"
	case .Uninit: return "untyped uninit"
	}
	names := [?]string{
		"",
		"bool", "b8", "b16", "b32", "b64",
		"i8", "u8", "byte", "i16", "u16", "i32", "u32", "i64", "u64", "i128", "u128", "rune",
		"int", "uint", "uintptr",
		"f16", "f32", "f64",
		"complex32", "complex64", "complex128",
		"quaternion64", "quaternion128", "quaternion256",
		"rawptr", "string", "cstring", "string16", "cstring16", "any", "typeid",
		"i16le", "u16le", "i32le", "u32le", "i64le", "u64le", "i128le", "u128le",
		"i16be", "u16be", "i32be", "u32be", "i64be", "u64be", "i128be", "u128be",
		"f16le", "f32le", "f64le", "f16be", "f32be", "f64be",
	}
	index := int(basic.typed)
	if index <= 0 || index >= len(names) {return ""}
	return names[index]
}

@(private="package", require_results)
retained_default_type :: proc(artifact: Artifact, type: Type_ID) -> (Type_ID, Error) {
	basic, error := retained_basic_info(artifact, type)
	if error == .Invalid_Kind {return type, .None}
	if error != .None {return 0, error}
	kind: target.Basic_Kind
	switch basic.untyped {
	case .Invalid, .Nil, .Uninit: return type, .None
	case .Bool:       kind = .Bool
	case .Integer:    kind = .Int
	case .Float:      kind = .F64
	case .Complex:    kind = .Complex128
	case .Quaternion: kind = .Quaternion256
	case .String:     kind = .String
	case .Rune:       kind = .Rune
	}
	return retained_typed_basic(artifact, kind)
}

@(private="package", require_results)
retained_underlying_type :: proc(artifact: Artifact, type: Type_ID) -> (Type_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	current := type
	for _ in 0..=len(data.types) {
		canonical, identity_error := type_identity(artifact, current)
		if identity_error != .None {return 0, identity_error}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {return 0, info_error}
		if info.kind != .Distinct {return canonical, .None}
		if info.elem_a == 0 {return 0, .Invalid_Type}
		current = info.elem_a
	}
	return 0, .Dangling_Reference
}

@(private="package", require_results)
retained_underlying_basic :: proc(artifact: Artifact, type: Type_ID) -> (Retained_Basic, Error) {
	underlying, error := retained_underlying_type(artifact, type)
	if error != .None {return {}, error}
	return retained_basic_info(artifact, underlying)
}

@(private="package", require_results)
retained_value_class :: proc(artifact: Artifact, type: Type_ID) -> (Retained_Value_Class, Error) {
	basic, error := retained_underlying_basic(artifact, type)
	if error != .None {return {}, error}
	#partial switch basic.untyped {
	case .Bool:       return .Bool, .None
	case .Integer, .Rune: return .Integer, .None
	case .Float:      return .Float, .None
	case .Complex:    return .Complex, .None
	case .Quaternion: return .Quaternion, .None
	case .String:     return .String, .None
	case .Nil, .Uninit: return {}, .Invalid_Kind
	}
	#partial switch basic.typed {
	case .Bool, .B8, .B16, .B32, .B64: return .Bool, .None
	case .I8, .U8, .Byte, .I16, .U16, .I32, .U32, .I64, .U64, .I128, .U128, .Rune, .Int, .Uint, .Uintptr,
	     .I16le, .U16le, .I32le, .U32le, .I64le, .U64le, .I128le, .U128le,
	     .I16be, .U16be, .I32be, .U32be, .I64be, .U64be, .I128be, .U128be:
		return .Integer, .None
	case .F16, .F32, .F64, .F16le, .F32le, .F64le, .F16be, .F32be, .F64be:
		return .Float, .None
	case .Complex32, .Complex64, .Complex128: return .Complex, .None
	case .Quaternion64, .Quaternion128, .Quaternion256: return .Quaternion, .None
	case .String, .CString, .String16, .CString16: return .String, .None
	case .Rawptr: return .Pointer, .None
	}
	return {}, .Invalid_Kind
}

@(private="package", require_results)
retained_unary_allowed :: proc(artifact: Artifact, type: Type_ID, op: Exact_Unary) -> (bool, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .None {return false, error}
	switch op {
	case .Plus, .Negate:
		return class == .Integer || class == .Float || class == .Complex || class == .Quaternion, .None
	case .Complement:
		return class == .Integer || class == .Bool, .None
	case .Not:
		return class == .Bool, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_binary_allowed :: proc(artifact: Artifact, type: Type_ID, op: Exact_Binary) -> (bool, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .None {return false, error}
	numeric := class == .Integer || class == .Float || class == .Complex || class == .Quaternion
	switch op {
	case .Add: return numeric || class == .String, .None
	case .Sub, .Mul, .Div: return numeric, .None
	case .Rem, .Modulo, .Shl, .Shr: return class == .Integer, .None
	case .And, .Or, .Xor: return class == .Integer || class == .Bool, .None
	case .And_Not: return class == .Integer, .None
	case .Logical_And, .Logical_Or: return class == .Bool, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_comparison_allowed :: proc(artifact: Artifact, type: Type_ID, op: Exact_Comparison) -> (bool, Error) {
	class, error := retained_value_class(artifact, type)
	if error != .None {return false, error}
	switch op {
	case .Equal, .Not_Equal:
		return true, .None
	case .Less, .Less_Equal, .Greater, .Greater_Equal:
		return class == .Integer || class == .Float || class == .String || class == .Pointer, .None
	}
	return false, .Invalid_Kind
}

@(private="package", require_results)
retained_exact_destination :: proc(description: target.Description, kind: target.Basic_Kind) -> (Exact_Type, Error) {
	if !target.valid_description(description) {return {}, .Invalid_Value}
	destination := Exact_Type{size_bytes = target.basic_layout(description, kind).size}
	if description.byte_order == .Big {destination.endian = .Big}
	#partial switch kind {
	case .Bool, .B8, .B16, .B32, .B64:
		destination.kind = .Bool
	case .I8, .I16, .I32, .I64, .I128, .Int,
	     .I16le, .I32le, .I64le, .I128le, .I16be, .I32be, .I64be, .I128be:
		destination.kind, destination.signed = .Int, true
	case .Rune:
		destination.kind, destination.signed = .Rune, true
	case .U8, .Byte, .U16, .U32, .U64, .U128, .Uint, .Uintptr,
	     .U16le, .U32le, .U64le, .U128le, .U16be, .U32be, .U64be, .U128be:
		destination.kind = .Uint
	case .F16, .F32, .F64, .F16le, .F32le, .F64le, .F16be, .F32be, .F64be:
		destination.kind = .Float
	case .Complex32, .Complex64, .Complex128:
		destination.kind = .Complex
	case .Quaternion64, .Quaternion128, .Quaternion256:
		destination.kind = .Quaternion
	case .String, .CString:
		destination.kind = .String
	case .String16, .CString16:
		destination.kind = .String16
	case:
		return {}, .Invalid_Kind
	}
	#partial switch kind {
	case .I16le, .I32le, .I64le, .I128le, .U16le, .U32le, .U64le, .U128le, .F16le, .F32le, .F64le:
		destination.endian = .Little
	case .I16be, .I32be, .I64be, .I128be, .U16be, .U32be, .U64be, .U128be, .F16be, .F32be, .F64be:
		destination.endian = .Big
	}
	return destination, .None
}

@(private="package", require_results)
retained_convert_exact :: proc(input: Retained_Check_Input, value: Exact_Value, destination: Exact_Type, store: bool) -> (Exact_ID, Error) {
	buffer: [64]u8
	output := buffer[:]
	allocated: []u8
	defer if allocated != nil {delete(allocated, input.scratch)}
	for {
		converted, error := exact_convert(value, destination, output, input.scratch)
		if error == .Too_Small {
			if len(output) > max(int) / 2 {return 0, .Too_Large}
			next := make([]u8, len(output) * 2, input.scratch)
			if next == nil {return 0, .Allocation_Failed}
			if allocated != nil {delete(allocated, input.scratch)}
			allocated = next
			output = allocated
			continue
		}
		if error != .None {return 0, error}
		if !store {return 0, .None}
		return retained_store_exact((^Retained_Checker_Data)(input.checker), 0, converted)
	}
}

@(private="package", require_results)
retained_convert_to_typed :: proc(input: Retained_Check_Input, operand: Retained_Operand, destination: Type_ID) -> (Retained_Operand, Error) {
	if input.checker == nil {return {}, .Invalid_Value}
	if input.scratch.procedure == nil {return {}, .Invalid_Allocator}
	if operand.mode == .Invalid || operand.mode == .No_Value || operand.mode == .Type ||
	   operand.mode == .Builtin || operand.mode == .Procedure_Group || operand.mode == .Generic_Record ||
	   operand.type == 0 || destination == 0 {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	_, destination_error := type_info(data.artifact, destination)
	if destination_error != .None {return {}, destination_error}
	source, source_error := retained_basic_info(data.artifact, operand.type)
	if source_error == .Invalid_Kind {return operand, .None}
	if source_error != .None {return {}, source_error}
	if source.untyped == .Invalid {return operand, .None}
	target_basic, target_error := retained_underlying_basic(data.artifact, destination)
	if target_error != .None {return {}, target_error}
	if target_basic.typed == .Invalid {return {}, .Invalid_Kind}
	exact_type, exact_type_error := retained_exact_destination(input.description, target_basic.typed)
	if exact_type_error != .None {return {}, exact_type_error}
	#partial switch source.untyped {
	case .Bool:
		if exact_type.kind != .Bool {return {}, .Invalid_Value}
	case .String:
		if exact_type.kind != .String && exact_type.kind != .String16 {return {}, .Invalid_Value}
	case .Integer, .Rune, .Float:
		if exact_type.kind == .Bool || exact_type.kind == .String || exact_type.kind == .String16 {return {}, .Invalid_Value}
	case .Complex:
		if operand.mode == .Constant {
			if exact_type.kind == .Int || exact_type.kind == .Uint || exact_type.kind == .Rune {return {}, .Truncates}
			if exact_type.kind != .Complex && exact_type.kind != .Quaternion {return {}, .Invalid_Value}
		} else if exact_type.kind == .Bool || exact_type.kind == .String || exact_type.kind == .String16 {return {}, .Invalid_Value}
	case .Quaternion:
		if operand.mode == .Constant {
			if exact_type.kind == .Int || exact_type.kind == .Uint || exact_type.kind == .Rune {return {}, .Truncates}
			if exact_type.kind != .Quaternion {return {}, .Invalid_Value}
		} else if exact_type.kind == .Bool || exact_type.kind == .String || exact_type.kind == .String16 {return {}, .Invalid_Value}
	case:
		return {}, .Invalid_Kind
	}
	result := operand
	result.type = destination
	if operand.mode != .Constant {return result, .None}
	if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
	value := data.values[int(operand.exact) - 1].value
	id, convert_error := retained_convert_exact(input, value, exact_type, true)
	if convert_error != .None {return {}, convert_error}
	result.exact = id
	return result, .None
}

@(private="package", require_results)
retained_is_assignable_to :: proc(input: Retained_Check_Input, operand: Retained_Operand, destination: Type_ID, allow_array_programming: bool) -> (bool, Error) {
	if input.checker == nil {return false, .Invalid_Value}
	if input.scratch.procedure == nil {return false, .Invalid_Allocator}
	data := (^Retained_Checker_Data)(input.checker)
	artifact := data.artifact
	_, destination_error := type_info(artifact, destination)
	if destination_error != .None {return false, destination_error}
	if operand.mode == .Invalid || operand.mode == .Builtin || operand.mode == .No_Value {return false, .None}
	if operand.mode == .Type || operand.mode == .Procedure_Group || operand.mode == .Generic_Record {return false, .Invalid_Kind}
	same, same_error := types_equal(artifact, operand.type, destination)
	if same_error != .None {return false, same_error}
	if same {return true, .None}
	source_basic, source_error := retained_basic_info(artifact, operand.type)
	if source_error != .None && source_error != .Invalid_Kind {return false, source_error}
	if source_error == .None {
		#partial switch source_basic.untyped {
		case .Uninit: return true, .None
		case .Nil: return retained_nilable(artifact, destination)
		case:
		}
	}
	source_base, source_base_error := retained_underlying_type(artifact, operand.type)
	if source_base_error != .None {return false, source_base_error}
	source_info, source_info_error := type_info(artifact, source_base)
	if source_info_error != .None {return false, source_info_error}
	if source_info.kind == .Poly {return false, .Invalid_Kind}
	target_base, target_base_error := retained_underlying_type(artifact, destination)
	if target_base_error != .None {return false, target_base_error}
	target_info, target_info_error := type_info(artifact, target_base)
	if target_info_error != .None {return false, target_info_error}
	if target_info.kind == .Any || target_info.kind == .Basic && target_info.basic.typed == .Any {
		if operand.mode == .Context {return false, .Invalid_Kind}
		return true, .None
	}
	if (target_info.kind == .Array || target_info.kind == .SIMD) && allow_array_programming {
		element, element_error := retained_underlying_type(artifact, target_info.elem_a)
		if element_error != .None {return false, element_error}
		element_info, element_info_error := type_info(artifact, element)
		if element_info_error != .None {return false, element_info_error}
		if element_info.kind == .Any || element_info.kind == .Basic && element_info.basic.typed == .Any {
			equal, equal_error := types_equal(artifact, operand.type, target_info.elem_a)
			if equal_error != .None || equal {return equal, equal_error}
			return false, .Invalid_Kind
		}
		return retained_is_assignable_to(input, operand, target_info.elem_a, allow_array_programming)
	}
	if target_info.kind == .Matrix {
		if target_info.rows != target_info.cols {return false, .None}
		return retained_is_assignable_to(input, operand, target_info.elem_a, allow_array_programming)
	}
	if source_error == .None && source_basic.untyped != .Invalid {
		if target_info.kind != .Basic {return false, .Invalid_Kind}
		exact_type, exact_type_error := retained_exact_destination(input.description, target_info.basic.typed)
		if exact_type_error != .None {return false, exact_type_error}
		if operand.mode == .Constant {
			if operand.exact == 0 || u64(operand.exact) > u64(len(data.values)) {return false, .Invalid_Value}
			_, exact_error := retained_convert_exact(input, data.values[int(operand.exact) - 1].value, exact_type, false)
			if exact_error == .Invalid_Value || exact_error == .Overflow || exact_error == .Truncates {
				return false, .None
			}
			if exact_error != .None {return false, exact_error}
			return true, .None
		}
		#partial switch source_basic.untyped {
		case .Bool: return exact_type.kind == .Bool, .None
		case .Integer, .Rune: return exact_type.kind == .Int || exact_type.kind == .Uint || exact_type.kind == .Rune, .None
		case .Float: return exact_type.kind == .Float, .None
		case .Complex: return exact_type.kind == .Complex || exact_type.kind == .Quaternion, .None
		case .Quaternion: return exact_type.kind == .Quaternion, .None
		case .String: return exact_type.kind == .String || exact_type.kind == .String16, .None
		}
		return false, .Invalid_Kind
	}
	if (source_info.kind == .Pointer || source_info.kind == .Multi_Pointer) &&
	   (target_info.kind == .Pointer || target_info.kind == .Multi_Pointer) {
		if source_info.kind != target_info.kind {
			equal, equal_error := types_equal(artifact, source_info.elem_a, target_info.elem_a)
			if equal_error != .None || equal {return equal, equal_error}
		}
		return false, .Invalid_Kind
	}
	if source_info.kind == .Pointer || source_info.kind == .Multi_Pointer {
		canonical, canonical_error := type_identity(artifact, destination)
		if canonical_error != .None {return false, canonical_error}
		canonical_info, canonical_info_error := type_info(artifact, canonical)
		if canonical_info_error != .None {return false, canonical_info_error}
		if canonical_info.kind == .Raw_Pointer ||
		   canonical_info.kind == .Basic && canonical_info.basic.typed == .Rawptr {return true, .None}
		return false, .Invalid_Kind
	}
	if source_info.kind == .Basic && target_info.kind == .Basic {
		#partial switch target_info.basic.typed {
		case .Complex32, .Quaternion64: return source_info.basic.typed == .F16, .None
		case .Complex64, .Quaternion128: return source_info.basic.typed == .F32, .None
		case .Complex128, .Quaternion256: return source_info.basic.typed == .F64, .None
		}
		return false, .None
	}
	return false, .Invalid_Kind
}

@(private="package")
retained_assignment_article :: proc "contextless" (context_name: string) -> string {
	switch context_name {
	case "bit_set literal", "constant declaration", "dynamic array literal", "map index",
	     "map literal", "matrix literal", "polymorphic type argument", "procedure argument",
	     "simd vector literal", "slice literal", "structure literal", "variable declaration":
		return "a "
	case "'any' literal", "array literal", "enumerated array literal":
		return "an "
	}
	return ""
}

@(private="package")
retained_check_assignment :: proc(input: Retained_Check_Input, operand: Retained_Operand, destination: Type_ID, context_name: string, allow_array_programming: bool, report: ^Uncovered_Report) -> (Retained_Operand, Error) {
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return {}, input_error}
	if operand.mode == .Invalid {return operand, .None}
	if operand.mode == .No_Value || operand.mode == .Type || operand.mode == .Builtin || operand.mode == .Procedure_Group || operand.mode == .Generic_Record {
		return retained_expr_uncovered(input, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	source_basic, source_error := retained_basic_info(data.artifact, operand.type)
	if source_error != .None && source_error != .Invalid_Kind {return {}, source_error}
	untyped := source_error == .None && source_basic.untyped != .Invalid
	result := operand
	if untyped {
		if source_basic.untyped == .Nil {
			if destination == 0 || operand.mode != .Value || operand.exact != 0 {
				return retained_expr_uncovered(input, report)
			}
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, destination, &path, 0) {
				return retained_expr_uncovered(input, report)
			}
			nilable, nil_error := retained_nilable(data.artifact, destination)
			if nil_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
			if nil_error != .None {return {}, nil_error}
			if !nilable {return retained_expr_uncovered(input, report)}
			base, base_error := retained_underlying_type(data.artifact, destination)
			if base_error != .None {return {}, base_error}
			info, info_error := type_info(data.artifact, base)
			if info_error != .None {return {}, info_error}
			if info.kind == .Basic && info.basic.typed != .Any {result.type = destination}
			return result, .None
		}
		if source_basic.untyped == .Uninit {
			return retained_expr_uncovered(input, report)
		}
		target_type := destination
		if destination != 0 {
			base, base_error := retained_underlying_type(data.artifact, destination)
			if base_error != .None {return {}, base_error}
			info, info_error := type_info(data.artifact, base)
			if info_error != .None {return {}, info_error}
			if allow_array_programming && (info.kind == .Array || info.kind == .SIMD) {
				artifact, artifact_error := artifact_data(data.artifact)
				if artifact_error != .None {return {}, artifact_error}
				path: [65]Type_ID
				if !retained_type_proven(artifact, destination, &path, 0) {return retained_expr_uncovered(input, report)}
			}
			for allow_array_programming && (info.kind == .Array || info.kind == .SIMD) {
				target_type = info.elem_a
				base, base_error = retained_underlying_type(data.artifact, target_type)
				if base_error != .None {return {}, base_error}
				info, info_error = type_info(data.artifact, base)
				if info_error != .None {return {}, info_error}
			}
			if info.kind == .Any || info.kind == .Basic && info.basic.typed == .Any {target_type = 0}
		}
		if target_type == 0 {
			target_type, input_error = retained_default_type(data.artifact, operand.type)
			if input_error != .None {return {}, input_error}
		}
		result, input_error = retained_convert_to_typed(input, operand, target_type)
		if input_error == .Invalid_Kind || input_error == .Invalid_Value || input_error == .Overflow || input_error == .Truncates {
			return retained_expr_uncovered(input, report)
		}
		if input_error != .None {return {}, input_error}
	}
	if destination == 0 {return result, .None}
	if !untyped && (result.mode == .Value || result.mode == .Variable) {
		relation, relation_error := retained_type_assignment_relation(data.artifact, result.type, destination)
		if relation_error != .None && relation_error != .Uncovered_Construct {return {}, relation_error}
		if relation_error == .None && relation.kind != .Not_Assignable {return result, .None}
	}
	assignable, assign_error := retained_is_assignable_to(input, result, destination, allow_array_programming)
	if assign_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if assign_error != .None {return {}, assign_error}
	if assignable {return result, .None}
	if input.diagnostics == nil {return retained_expr_uncovered(input, report)}
	from, from_error := retained_underlying_basic(data.artifact, result.type)
	to, to_error := retained_underlying_basic(data.artifact, destination)
	if from_error == .Invalid_Kind || to_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if from_error != .None {return {}, from_error}
	if to_error != .None {return {}, to_error}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	from_name, from_ok := render_deref_type(data.artifact, result.type, input.description, scratch)
	to_name, to_ok := render_deref_type(data.artifact, destination, input.description, scratch)
	if !from_ok || !to_ok {return retained_expr_uncovered(input, report)}
	if from_name == "" || to_name == "" {return retained_expr_uncovered(input, report)}
	from_package, to_package := "", ""
	if from_name == to_name {
		from_found, to_found: bool
		from_package, from_found, input_error = retained_type_diagnostic_package(input, result.type)
		if input_error != .None {return {}, input_error}
		to_package, to_found, input_error = retained_type_diagnostic_package(input, destination)
		if input_error != .None {return {}, input_error}
		if !from_found || !to_found {return retained_expr_uncovered(input, report)}
	}
	from_class, from_class_error := retained_value_class(data.artifact, result.type)
	to_class, to_class_error := retained_value_class(data.artifact, destination)
	if from_class_error == .Invalid_Kind || to_class_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if from_class_error != .None {return {}, from_class_error}
	if to_class_error != .None {return {}, to_class_error}
	if from_class == .Pointer || to_class == .Pointer {return retained_expr_uncovered(input, report)}
	if result.mode == .Constant && to_class == .Integer {
		if result.exact == 0 || u64(result.exact) > u64(len(data.values)) {return {}, .Invalid_Value}
		if data.values[int(result.exact) - 1].value.kind == .Integer {return retained_expr_uncovered(input, report)}
	}
	expression, node_error := syntax.node(input.tree, result.provenance.id)
	if node_error != .None || expression.span != result.provenance.span ||
	   expression.span.end < expression.span.start || expression.span.end - expression.span.start > u64(max(int) - 256) {
		return {}, .Invalid_Value
	}
	spelling_buffer := make([]u8, max(1, int(expression.span.end - expression.span.start)), input.scratch)
	if spelling_buffer == nil {return {}, .Allocation_Failed}
	defer delete(spelling_buffer, input.scratch)
	spelling, spelling_error := retained_simple_expression_text(input, result.provenance.id, spelling_buffer)
	if spelling_error == .Invalid_Kind {return retained_expr_uncovered(input, report)}
	if spelling_error != .None {return {}, spelling_error}
	article := retained_assignment_article(context_name)
	remaining := max(int) - 256
	for part in ([?]string{spelling, context_name, from_name, to_name, from_package, to_package}) {
		if len(part) > remaining {return {}, .Too_Large}
		remaining -= len(part)
	}
	message := make([]u8, max(int) - remaining, input.scratch)
	if message == nil {return {}, .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, "Cannot assign value '")
	at += copy(message[at:], spelling)
	at += copy(message[at:], "' of type '")
	at += copy(message[at:], from_name)
	if from_package != "" {
		at += copy(message[at:], " (package ")
		at += copy(message[at:], from_package)
		at += copy(message[at:], ")")
	}
	at += copy(message[at:], "' to '")
	at += copy(message[at:], to_name)
	if to_package != "" {
		at += copy(message[at:], " (package ")
		at += copy(message[at:], to_package)
		at += copy(message[at:], ")")
	}
	at += copy(message[at:], "' in ")
	at += copy(message[at:], article)
	at += copy(message[at:], context_name)
	notes: [1]string
	note_count := 0
	if from.untyped == .Invalid && to.untyped == .Invalid {
		from_base, from_base_error := retained_underlying_type(data.artifact, result.type)
		to_base, to_base_error := retained_underlying_type(data.artifact, destination)
		if from_base_error != .None {return {}, from_base_error}
		if to_base_error != .None {return {}, to_base_error}
		same_base, same_base_error := types_equal(data.artifact, from_base, to_base)
		if same_base_error != .None {return {}, same_base_error}
		if same_base {
			prefix := "\tSuggestion: The expression may be directly casted to type "
			if len(to_name) > max(int) - len(prefix) {return {}, .Too_Large}
			note := make([]u8, len(prefix) + len(to_name), scratch)
			if note == nil {return {}, .Allocation_Failed}
			copy(note, prefix)
			copy(note[len(prefix):], to_name)
			notes[0], note_count = string(note), 1
		}
	}
	code := "SEM002"
	if retained_basic_spelling(from) != from_name || retained_basic_spelling(to) != to_name {
		code = "SEM_NAMED_ASSIGNMENT"
	}
	record_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = code, severity = .Error, primary = expression.span, message = string(message[:at]),
		notes = notes[:note_count],
	})
	if record_error != .None {return {}, record_error}
	result.mode, result.type, result.exact, result.symbol, result.builtin = .Invalid, 0, 0, 0, 0
	return result, .None
}

@(private="package", require_results)
retained_integer_zero_policy :: proc(options: Check_Options) -> (Exact_Zero_Policy, Error) {
	switch options.integer_division_by_zero {
	case .Unspecified, .Trap: return .Trap, .None
	case .Zero: return .Zero, .None
	case .Self: return .Self, .None
	case .All_Bits: return .All_Bits, .None
	}
	return .Trap, .Invalid_Kind
}
