package semantic

import "core:mem"

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"

@(private="package")
retained_builtin_atomic_name :: proc(id: Builtin_ID) -> string {
	#partial switch Builtin_Kind(id) {
	case .Intrinsic_Atomic_Exchange_Explicit: return "atomic_exchange_explicit"
	case .Intrinsic_Atomic_Compare_Exchange_Weak_Explicit: return "atomic_compare_exchange_weak_explicit"
	case .Intrinsic_Atomic_Compare_Exchange_Strong_Explicit: return "atomic_compare_exchange_strong_explicit"
	case .Intrinsic_Atomic_Load_Explicit: return "atomic_load_explicit"
	case .Intrinsic_Atomic_Store_Explicit: return "atomic_store_explicit"
	case .Intrinsic_Atomic_Thread_Fence: return "atomic_thread_fence"
	case .Intrinsic_Atomic_Signal_Fence: return "atomic_signal_fence"
	}
	return retained_builtin_atomic_arithmetic_name(id)
}

@(private="package", require_results)
retained_builtin_atomic_order_span :: proc(tree: syntax.Tree, order_id: syntax.Node_ID) -> (source.Span, Error) {
	node, node_error := syntax.node(tree, order_id)
	if node_error != .None {return {}, .Invalid_Value}
	if node.kind != .Implicit_Selector_Expression {return node.span, .None}
	operator, operator_error := syntax.first_child(tree, order_id)
	if operator_error != .None || operator == 0 {return {}, .Invalid_Value}
	name, name_error := syntax.next_sibling(tree, operator)
	if name_error != .None || name == 0 {return {}, .Invalid_Value}
	name_node, name_node_error := syntax.node(tree, name)
	if name_node_error != .None || name_node.kind != .Name {return {}, .Invalid_Value}
	return name_node.span, .None
}

@(private="package")
retained_builtin_atomic_fence :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, order_id: syntax.Node_ID) -> (Retained_Operand, Error) {
	order, order_error := retained_builtin_atomic_order(input, id, report, order_id, "")
	if order_error != .None {return {}, order_error}
	if order < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if order == 0 || order == 1 {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		order_span, span_error := retained_builtin_atomic_order_span(input.tree, order_id)
		if span_error != .None {return {}, span_error}
		buffer: [192]u8
		at := copy(buffer[:], "Illegal memory ordering for '")
		at += copy(buffer[at:], retained_builtin_atomic_name(id))
		at += copy(buffer[at:], "', got .")
		names := RETAINED_ATOMIC_ORDER_FIELDS
		at += copy(buffer[at:], names[order].name)
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = order_span, message = string(buffer[:at]),
		}); error != .None {return {}, error}
	}
	return {mode = .No_Value, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_atomic_illegal_order :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, order_id: syntax.Node_ID, order: int) -> Error {
	if input.diagnostics == nil {return retained_uncovered_builtin(input, id, report)}
	order_span, span_error := retained_builtin_atomic_order_span(input.tree, order_id)
	if span_error != .None {return span_error}
	name := retained_builtin_atomic_name(id)
	if name == "" || order < 0 || order >= len(RETAINED_ATOMIC_ORDER_FIELDS) {return retained_uncovered_builtin(input, id, report)}
	order_names := RETAINED_ATOMIC_ORDER_FIELDS
	buffer: [192]u8
	at := copy(buffer[:], "Illegal memory order .")
	at += copy(buffer[at:], order_names[order].name)
	at += copy(buffer[at:], " for '")
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], "'")
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM013", severity = .Error, primary = order_span, message = string(buffer[:at]),
	})
}

@(private="package")
retained_builtin_atomic_load_explicit :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	pointer, pointer_error := retained_builtin_atomic_pointee(input, id, report, node, first, "atomic_load_explicit")
	if pointer_error != .None || pointer.mode == .Invalid {return pointer, pointer_error}
	order_id, next_error := syntax.next_sibling(input.tree, first)
	if next_error != .None || order_id == 0 {return {}, .Invalid_Value}
	order, order_error := retained_builtin_atomic_order(input, id, report, order_id, "")
	if order_error != .None {return {}, order_error}
	if order < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if order == 3 || order == 4 {
		if error := retained_builtin_atomic_illegal_order(input, id, report, order_id, order); error != .None {return {}, error}
	}
	return pointer, .None
}

@(private="package")
retained_builtin_atomic_store_explicit :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	pointer, pointer_error := retained_builtin_atomic_pointee(input, id, report, node, first, "atomic_store_explicit")
	if pointer_error != .None || pointer.mode == .Invalid {return pointer, pointer_error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	order_id, next_error := syntax.next_sibling(input.tree, second)
	if next_error != .None || order_id == 0 {return {}, .Invalid_Value}
	nested := input
	nested.node, nested.expected_type = second, pointer.type
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	assigned, assignment_error := retained_check_assignment(nested, value, pointer.type, "atomic_store_explicit", false, report)
	if assignment_error != .None {return {}, assignment_error}
	if assigned.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	order, order_error := retained_builtin_atomic_order(input, id, report, order_id, "")
	if order_error != .None {return {}, order_error}
	if order < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	if order == 1 || order == 2 || order == 4 {
		if error := retained_builtin_atomic_illegal_order(input, id, report, order_id, order); error != .None {return {}, error}
	}
	return Retained_Operand{mode = .No_Value, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_atomic_pointee :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID, name: string) -> (Retained_Operand, Error) {
	argument, argument_error := syntax.node(input.tree, first)
	if argument_error != .None {return {}, .Invalid_Value}
	if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
		return {}, retained_uncovered_builtin(input, id, report)
	}
	nested := input
	nested.node, nested.expected_type = first, 0
	pointer, error := check_retained_expression(nested, report)
	if error != .None {return {}, error}
	#partial switch pointer.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return {}, retained_uncovered_builtin(input, id, report)
	}
	data := (^Retained_Checker_Data)(input.checker)
	direct, direct_error := type_info(data.artifact, pointer.type)
	if direct_error != .None {return {}, direct_error}
	if direct.kind == .Tuple {return {}, retained_uncovered_builtin(input, id, report)}
	base, base_error := retained_underlying_type(data.artifact, pointer.type)
	if base_error != .None {return {}, base_error}
	info, info_error := type_info(data.artifact, base)
	if info_error != .None {return {}, info_error}
	prefix := ""
	if info.kind != .Pointer {
		prefix = "Expected a pointer for '"
	} else {
		element, element_error := retained_underlying_type(data.artifact, info.elem_a)
		if element_error != .None {return {}, element_error}
		element_info, element_info_error := type_info(data.artifact, element)
		if element_info_error != .None {return {}, element_info_error}
		valid := false
		invalid := false
		#partial switch element_info.kind {
		case .Pointer, .Multi_Pointer, .Proc, .Raw_Pointer, .CString:
			valid = true
		case .Enum, .Bit_Field:
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, info.elem_a, &path, 0) {return {}, retained_uncovered_builtin(input, id, report)}
			class, class_error := retained_value_class(data.artifact, element_info.elem_a)
			if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
			if class_error != .None {return {}, class_error}
			valid = class == .Integer
		case .Bit_Set:
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return {}, artifact_error}
			path: [65]Type_ID
			if !retained_type_proven(artifact, info.elem_a, &path, 0) || !target.valid_description(input.description) {
				return {}, retained_uncovered_builtin(input, id, report)
			}
			size, _, size_error := retained_type_extent(data.artifact, info.elem_a, input.description)
			if size_error == .Invalid_Kind || size_error == .Unresolved {return {}, retained_uncovered_builtin(input, id, report)}
			if size_error != .None {return {}, size_error}
			valid = size == 1 || size == 2 || size == 4 || size == 8 || size == 16
		case .Struct:
			invalid = true
		case .Basic:
			basic, basic_error := retained_basic_info(data.artifact, element)
			if basic_error != .None {return {}, basic_error}
			if basic.untyped != .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
			class, class_error := retained_value_class(data.artifact, element)
			if class_error == .Invalid_Kind {return {}, retained_uncovered_builtin(input, id, report)}
			if class_error != .None {return {}, class_error}
			valid = class == .Integer || class == .Float || class == .Bool || class == .Pointer ||
			        basic.typed == .CString || basic.typed == .CString16
			invalid = !valid
		}
		if !valid && !invalid {return {}, retained_uncovered_builtin(input, id, report)}
		if valid {return Retained_Operand{mode = .Value, type = info.elem_a, provenance = {input.node, node.span}}, .None}
		prefix = "Only an integer, floating-point, boolean, or pointer can be used as an atomic for '"
	}
	if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
	buffer: [256]u8
	if len(prefix) + len(name) + 1 > len(buffer) {return {}, .Too_Large}
	at := copy(buffer[:], prefix)
	at += copy(buffer[at:], name)
	at += copy(buffer[at:], "'")
	finding := diagnostic.Message{code = "SEM013", severity = .Error, primary = pointer.provenance.span, message = string(buffer[:at])}
	if record_error := retained_record_diagnostic(input.diagnostics, finding); record_error != .None {return {}, record_error}
	return Retained_Operand{mode = .Invalid, provenance = {input.node, node.span}}, .None
}

@(private="package")
retained_builtin_atomic_exchange :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	pointer, pointer_error := retained_builtin_atomic_pointee(input, id, report, node, first, "atomic_exchange_explicit")
	if pointer_error != .None || pointer.mode == .Invalid {return pointer, pointer_error}
	second, second_error := syntax.next_sibling(input.tree, first)
	if second_error != .None || second == 0 {return {}, .Invalid_Value}
	order_id, order_error := syntax.next_sibling(input.tree, second)
	if order_error != .None || order_id == 0 {return {}, .Invalid_Value}
	for argument_id in ([2]syntax.Node_ID{second, order_id}) {
		argument, argument_error := syntax.node(input.tree, argument_id)
		if argument_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
			return {}, retained_uncovered_builtin(input, id, report)
		}
	}
	nested := input
	nested.node, nested.expected_type = second, pointer.type
	value, value_error := check_retained_expression(nested, report)
	if value_error != .None {return {}, value_error}
	assigned, assignment_error := retained_check_assignment(nested, value, pointer.type, "atomic_exchange_explicit", false, report)
	if assignment_error != .None {return {}, assignment_error}
	if assigned.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	checked_order, check_error := retained_builtin_atomic_order(input, id, report, order_id, "")
	if check_error != .None {return {}, check_error}
	if checked_order < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	return pointer, .None
}

@(private="package")
retained_builtin_atomic_order :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, order_id: syntax.Node_ID, role: string) -> (int, Error) {
	_, order_type, identity_error := retained_intrinsics_atomic_memory_order(input.checker)
	if identity_error == .Unresolved {return 0, retained_uncovered_builtin(input, id, report)}
	if identity_error != .None {return 0, identity_error}
	nested := input
	nested.node, nested.expected_type = order_id, order_type
	diagnostic_start := 0
	if input.diagnostics != nil {diagnostic_start = input.diagnostics.message_count}
	order, check_error := check_retained_expression(nested, report)
	if check_error != .None {return 0, check_error}
	if order.mode == .Invalid {
		if input.diagnostics != nil && !retained_call_diagnostics_clean(input, diagnostic_start) {return -1, .None}
		return 0, retained_uncovered_builtin(input, id, report)
	}
	#partial switch order.mode {
	case .Value, .Context, .Variable, .Constant, .Map_Index, .Optional_Ok, .Optional_Ok_Pointer,
	     .SOA_Variable, .Swizzle_Value, .Swizzle_Variable:
	case: return 0, retained_uncovered_builtin(input, id, report)
	}
	if order.type == 0 {return 0, retained_uncovered_builtin(input, id, report)}
	data := (^Retained_Checker_Data)(input.checker)
	equal, equal_error := types_equal(data.artifact, order.type, order_type)
	if equal_error != .None {return 0, equal_error}
	if !equal || order.mode != .Constant {
		if input.diagnostics == nil {return 0, retained_uncovered_builtin(input, id, report)}
		arena: mem.Dynamic_Arena
		mem.dynamic_arena_init(&arena, input.scratch, input.scratch)
		defer mem.dynamic_arena_destroy(&arena)
		type_name, rendered := render_member_type(data.artifact, order.type, input.description, mem.dynamic_arena_allocator(&arena))
		if !rendered {return 0, retained_uncovered_builtin(input, id, report)}
		name := retained_builtin_atomic_name(id)
		if name == "" {return 0, retained_uncovered_builtin(input, id, report)}
		if len(type_name) > max(int) - 256 {return 0, .Too_Large}
		buffer := make([]u8, len(type_name) + 256, input.scratch)
		if buffer == nil {return 0, .Allocation_Failed}
		defer delete(buffer, input.scratch)
		at := copy(buffer, "Expected a constant Atomic_Memory_Order value for ")
		if role != "" {
			at += copy(buffer[at:], "the ")
			at += copy(buffer[at:], role)
			at += copy(buffer[at:], " of ")
		}
		at += copy(buffer[at:], "'")
		at += copy(buffer[at:], name)
		at += copy(buffer[at:], "', got ")
		at += copy(buffer[at:], type_name)
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = order.provenance.span, message = string(buffer[:at]),
		}); error != .None {return 0, error}
		return -1, .None
	}
	if order.exact == 0 || u64(order.exact) > u64(len(data.values)) {return 0, retained_uncovered_builtin(input, id, report)}
	actual := data.values[int(order.exact) - 1].value
	for text, index in ([6]string{"0", "1", "2", "3", "4", "5"}) {
		expected := Exact_Value{kind = .Integer, components = {{kind = .Integer, text = text}, {}, {}, {}}}
		matches, compare_error := exact_compare(.Equal, actual, expected, input.scratch)
		if compare_error == .Invalid_Kind {return 0, retained_uncovered_builtin(input, id, report)}
		if compare_error != .None {return 0, compare_error}
		if matches {return index, .None}
	}
	if actual.kind != .Integer || actual.components[0].kind != .Integer {
		return 0, retained_uncovered_builtin(input, id, report)
	}
	value, known := parse_decimal_i64(actual.components[0].text)
	if !known || input.diagnostics == nil {return 0, retained_uncovered_builtin(input, id, report)}
	digits: [32]u8
	text := render_i64(value, digits[:])
	buffer: [96]u8
	at := copy(buffer[:], "Illegal Atomic_Memory_Order value, got ")
	at += copy(buffer[at:], text)
	if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM013", severity = .Error, primary = order.provenance.span, message = string(buffer[:at]),
	}); error != .None {return 0, error}
	return -1, .None
}

@(private="package")
retained_builtin_atomic_compare_exchange :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, node: syntax.Node, first: syntax.Node_ID) -> (Retained_Operand, Error) {
	name := retained_builtin_atomic_name(id)
	if name == "" {return {}, retained_uncovered_builtin(input, id, report)}
	pointer, pointer_error := retained_builtin_atomic_pointee(input, id, report, node, first, name)
	if pointer_error != .None || pointer.mode == .Invalid {return pointer, pointer_error}
	arguments: [4]syntax.Node_ID
	current := first
	for &argument_id in arguments {
		next, next_error := syntax.next_sibling(input.tree, current)
		if next_error != .None || next == 0 {return {}, .Invalid_Value}
		argument, argument_error := syntax.node(input.tree, next)
		if argument_error != .None {return {}, .Invalid_Value}
		if !retained_is_expression(argument.kind) || argument.kind == .Named_Argument || argument.kind == .Spread_Argument {
			return {}, retained_uncovered_builtin(input, id, report)
		}
		argument_id, current = next, next
	}
	nested := input
	values: [2]Retained_Operand
	for argument_id, i in arguments[:2] {
		nested.node, nested.expected_type = argument_id, pointer.type
		value, value_error := check_retained_expression(nested, report)
		if value_error != .None {return {}, value_error}
		values[i] = value
	}
	for argument_id, i in arguments[:2] {
		nested.node = argument_id
		assigned, assignment_error := retained_check_assignment(nested, values[i], pointer.type, name, false, report)
		if assignment_error != .None {return {}, assignment_error}
		if assigned.mode == .Invalid {return {}, retained_uncovered_builtin(input, id, report)}
	}
	success, success_error := retained_builtin_atomic_order(input, id, report, arguments[2], "success ordering")
	if success_error != .None {return {}, success_error}
	if success < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	failure, failure_error := retained_builtin_atomic_order(input, id, report, arguments[3], "failure ordering")
	if failure_error != .None {return {}, failure_error}
	if failure < 0 {return {mode = .Invalid, provenance = {input.node, node.span}}, .None}
	data := (^Retained_Checker_Data)(input.checker)
	comparable, comparable_error := retained_type_comparable(data.artifact, pointer.type)
	if comparable_error == .Uncovered_Construct {return {}, retained_uncovered_builtin(input, id, report)}
	if comparable_error != .None {return {}, comparable_error}
	if !comparable {return {}, retained_uncovered_builtin(input, id, report)}
	valid := false
	switch success {
	case 0, 3: valid = failure == 0
	case 1: valid = failure == 0 || failure == 1
	case 2, 4: valid = failure == 0 || failure == 1 || failure == 2
	case 5: valid = failure == 0 || failure == 1 || failure == 2 || failure == 5
	}
	if !valid {
		if input.diagnostics == nil {return {}, retained_uncovered_builtin(input, id, report)}
		order_node, node_error := syntax.node(input.tree, arguments[2])
		if node_error != .None {return {}, .Invalid_Value}
		order_names := RETAINED_ATOMIC_ORDER_FIELDS
		buffer: [256]u8
		at := copy(buffer[:], "Illegal memory order pairing for '")
		at += copy(buffer[at:], name)
		at += copy(buffer[at:], "', success = .")
		at += copy(buffer[at:], order_names[success].name)
		at += copy(buffer[at:], ", failure = .")
		at += copy(buffer[at:], order_names[failure].name)
		if error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
			code = "SEM013", severity = .Error, primary = order_node.span, message = string(buffer[:at]),
		}); error != .None {return {}, error}
	}
	pointer.mode = .Optional_Ok
	return pointer, .None
}
