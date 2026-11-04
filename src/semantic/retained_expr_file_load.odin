package semantic

import "../diagnostic"
import "../syntax"

@(private="package")
retained_file_load_type :: proc(input: Retained_Check_Input, type: Type_ID) -> (valid, known: bool, error: Error) {
	data := (^Retained_Checker_Data)(input.checker)
	underlying, underlying_error := retained_underlying_type(data.artifact, type)
	if underlying_error != .None {return false, false, underlying_error}
	info, info_error := type_info(data.artifact, underlying)
	if info_error != .None {return false, false, info_error}
	basic := retained_legacy_basic(info)
	#partial switch basic {
	case .String, .CString: return true, true, .None
	case .String16, .CString16: return false, false, .None
	}
	if info.kind == .Basic {return false, true, .None}
	if info.kind != .Slice {return false, true, .None}
	element := info.elem_a
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, false, artifact_error}
	for _ in 0..=len(artifact.types) {
		element, underlying_error = retained_underlying_type(data.artifact, element)
		if underlying_error != .None {return false, false, underlying_error}
		info, info_error = type_info(data.artifact, element)
		if info_error != .None {return false, false, info_error}
		#partial switch info.kind {
		case .Array, .SIMD, .Matrix:
			element = info.elem_a
			continue
		case .Basic:
			class, class_error := retained_value_class(data.artifact, element)
			if class_error == .Invalid_Kind {return false, true, .None}
			if class_error != .None {return false, false, class_error}
			return class == .Bool || class == .Integer || class == .Float ||
			       class == .Complex || class == .Quaternion, true, .None
		case .Pointer, .Multi_Pointer, .Slice, .Dynamic_Array, .Proc, .Map:
			return false, true, .None
		case:
			return false, false, .None
		}
	}
	return false, false, .Dangling_Reference
}

@(private="package")
retained_file_load :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, arguments: syntax.Node_ID, path_operand: Retained_Operand) -> (Retained_Operand, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	first, first_error := syntax.first_child(input.tree, arguments)
	if first_error != .None || first == 0 {return {}, .Invalid_Value}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None {return {}, .Invalid_Value}
	result_type: Type_ID
	if second != 0 {
		operand, operand_error := retained_builtin_expression_or_type(input, report, second)
		if operand_error != .None {return {}, operand_error}
		if operand.mode != .Type || operand.type == 0 {return retained_expr_uncovered(input, report)}
		valid, known, type_error := retained_file_load_type(input, operand.type)
		if type_error != .None {return {}, type_error}
		if !known || !valid {return retained_expr_uncovered(input, report)}
		result_type = operand.type
	} else if input.expected_type != 0 {
		valid, known, type_error := retained_file_load_type(input, input.expected_type)
		if type_error != .None {return {}, type_error}
		if !known {return retained_expr_uncovered(input, report)}
		if valid {result_type = input.expected_type}
	}
	if result_type == 0 {
		byte_type, byte_error := retained_typed_basic(data.artifact, .U8)
		if byte_error != .None {return {}, byte_error}
		slice, slice_error := artifact_slice(data.artifact, byte_type)
		if slice_error != .None {return {}, slice_error}
		result_type = slice
	}
	path := data.values[int(path_operand.exact)-1].value.string_value
	exact, found, read_error := retained_file_read_contents(input, report, node, path, "load")
	if read_error != .None {return {}, read_error}
	if !found {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	return {mode = .Constant, type = result_type, exact = exact, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_file_read_contents :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, node: syntax.Node, path, name: string) -> (Exact_ID, bool, Error) {
	if input.file_reader.read == nil {return 0, false, retained_uncovered_node(input, report)}
	data := (^Retained_Checker_Data)(input.checker)
	contents, resolved: []u8
	defer if contents != nil {delete(contents, input.scratch)}
	defer if resolved != nil {delete(resolved, input.scratch)}
	for {
		read, read_error := input.file_reader.read(input.file_reader.user_data, node.span.file, path, .Contents, contents, resolved)
		if read_error != .None {return 0, false, read_error}
		if read.content_count < 0 || read.path_count < 0 {return 0, false, .Invalid_Value}
		if read.status == .Too_Small {
			if read.content_count <= len(contents) && read.path_count <= len(resolved) {return 0, false, .Invalid_Value}
			if read.content_count > len(contents) {
				if contents != nil {delete(contents, input.scratch)}
				contents = make([]u8, read.content_count, input.scratch)
				if len(contents) != read.content_count {return 0, false, .Allocation_Failed}
			}
			if read.path_count > len(resolved) {
				if resolved != nil {delete(resolved, input.scratch)}
				resolved = make([]u8, read.path_count, input.scratch)
				if len(resolved) != read.path_count {return 0, false, .Allocation_Failed}
			}
			continue
		}
		if read.status == .Unknown {return 0, false, retained_uncovered_node(input, report)}
		if read.content_count > len(contents) || read.path_count > len(resolved) {return 0, false, .Invalid_Value}
		if read.status == .Found {
			exact, exact_error := retained_store_exact(data, 0, exact_string(string(contents[:read.content_count])))
			return exact, exact_error == .None, exact_error
		}
		if read.status != .Not_Found && read.status != .Permission {return 0, false, retained_uncovered_node(input, report)}
		if input.diagnostics == nil || read.path_count == 0 {return 0, false, retained_uncovered_node(input, report)}
		callee, callee_error := syntax.first_child(input.tree, input.node)
		hash, hash_error := syntax.first_child(input.tree, callee)
		hash_node, node_error := syntax.node(input.tree, hash)
		if callee_error != .None || hash_error != .None || node_error != .None || hash_node.kind != .Operator {
			return 0, false, .Invalid_Value
		}
		if read.path_count > max(int) - 128 {return 0, false, .Too_Large}
		message := make([]u8, read.path_count + 128, input.scratch)
		if message == nil {return 0, false, .Allocation_Failed}
		defer delete(message, input.scratch)
		at := copy(message, "Failed to `#")
		at += copy(message[at:], name)
		at += copy(message[at:], "` file: ")
		at += copy(message[at:], resolved[:read.path_count])
		at += copy(message[at:], "; file cannot be found" if read.status == .Not_Found else "; file permissions problem")
		finding := diagnostic.Message{code = "SEM010", severity = .Error, primary = hash_node.span, message = string(message[:at])}
		if error := retained_record_diagnostic(input.diagnostics, finding); error != .None {return 0, false, error}
		return 0, false, .None
	}
}
