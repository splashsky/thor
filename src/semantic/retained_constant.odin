package semantic

import "../literal"
import "../source"
import "../syntax"
import "core:mem"

Exact_ID :: distinct u32
Retained_Checker :: distinct rawptr

Number_Literal_Reader :: struct {
	user_data: rawptr,
	decode: proc(user_data: rawptr, token: syntax.Token, output: []u8) -> (number: literal.Number, is_number: bool, error: Error),
}

@(private="package")
Retained_Exact :: struct {
	symbol: Symbol_ID,
	value: Exact_Value,
	storage: []u8,
	compound_elements: []Exact_ID,
}

@(private="package")
Retained_Checker_Data :: struct {
	artifact: Artifact,
	allocator: mem.Allocator,
	values: [dynamic]Retained_Exact,
	exact_bulk_count: int,
	exact_bulk_storage: []u8,
	exact_bulk_elements: []Exact_ID,
	imports: [dynamic]Retained_Import,
	universe_scope: Scope_ID,
	universe: [dynamic]Retained_Universe_Binding,
	builtin_package_scope: Scope_ID,
	intrinsics_scope: Scope_ID,
	intrinsics: [dynamic]Retained_Intrinsic_Binding,
	declarations: [dynamic]Retained_Declaration,
	generic_declaration_index: [dynamic]int,
	generic_declarations_indexed: int,
	lexical_operands: [dynamic]Retained_Lexical_Operand,
	procedure_bodies: [dynamic]Retained_Procedure_Body_Scope,
	nested_procedures: [dynamic]Retained_Nested_Procedure,
	global_procedures: [dynamic]Retained_Global_Procedure,
	global_procedures_enabled: bool,
	generic_parameters: [dynamic]Retained_Generic_Parameter_Binding,
	active_declaration: int,
	conditional_epoch: u64,
	used_definitions: [dynamic]int,
	resolved_entities: [dynamic]Retained_Resolved_Entity,
	intrinsic_atomic_order_symbol: Symbol_ID,
	intrinsic_atomic_order_type: Type_ID,
	parameter_defaults: [dynamic]Retained_Parameter_Default,
	caller_expressions: [dynamic]Retained_Caller_Expression_Value,
	require_results_types: [dynamic]Type_ID,
	inline_policies: [dynamic]Retained_Procedure_Inline_Entry,
	deferred_procedures: [dynamic]Retained_Deferred_Procedure,
	procedure_links: [dynamic]Retained_Procedure_Link,
	procedure_instrumentation: [dynamic]Retained_Procedure_Instrumentation,
	procedure_optimizations: [dynamic]Retained_Procedure_Optimization,
	procedure_cold: [dynamic]Retained_Procedure_Cold,
	procedure_deprecations: [dynamic]Retained_Procedure_Deprecation,
	thread_local_variables: [dynamic]Retained_Thread_Local_Entry,
	type_cycles: [dynamic]Retained_Type_Cycle,
	type_path_frames: [dynamic]Retained_Type_Path_Frame,
	entry_point_uses: [dynamic]source.Span,
	program_obligations: [dynamic]Retained_Program_Obligation,
	program_obligations_enabled: bool,
	program_loop_tree: syntax.Tree,
	program_loop_node: syntax.Node_ID,
}

@(require_results)
create_retained_checker :: proc(artifact: Artifact, allocator: mem.Allocator) -> (Retained_Checker, Error) {
	_, artifact_error := artifact_writable(artifact)
	if artifact_error != .None {return nil, artifact_error}
	if allocator.procedure == nil {return nil, .Invalid_Allocator}
	data, allocation_error := new(Retained_Checker_Data, allocator)
	if allocation_error != nil || data == nil {return nil, .Allocation_Failed}
	data.allocator = allocator
	data.artifact = artifact
	values, values_error := make([dynamic]Retained_Exact, 0, 8, allocator)
	data.values = values
	if values_error != nil {
		delete(data.values)
		free(data, allocator)
		return nil, .Allocation_Failed
	}
	imports, imports_error := make([dynamic]Retained_Import, 0, 4, allocator)
	data.imports = imports
	if imports_error != nil {
		delete(data.values)
		delete(data.imports)
		free(data, allocator)
		return nil, .Allocation_Failed
	}
	universe, universe_error := make([dynamic]Retained_Universe_Binding, 0, 0, allocator)
	data.universe = universe
	if universe_error != nil {
		delete(data.values)
		delete(data.imports)
		delete(data.universe)
		free(data, allocator)
		return nil, .Allocation_Failed
	}
	intrinsics, intrinsics_error := make([dynamic]Retained_Intrinsic_Binding, 0, 0, allocator)
	data.intrinsics = intrinsics
	if intrinsics_error != nil {
		delete(data.values)
		delete(data.imports)
		delete(data.universe)
		delete(data.intrinsics)
		free(data, allocator)
		return nil, .Allocation_Failed
	}
	declarations, declarations_error := make([dynamic]Retained_Declaration, 0, 0, allocator)
	data.declarations = declarations
	if declarations_error != nil {
		delete(data.values)
		delete(data.imports)
		delete(data.universe)
		delete(data.intrinsics)
		delete(data.declarations)
		free(data, allocator)
		return nil, .Allocation_Failed
	}
	used_definitions, used_definitions_error := make([dynamic]int, 0, 0, allocator)
	data.used_definitions = used_definitions
	if used_definitions_error != nil {
		delete(data.values)
		delete(data.imports)
		delete(data.universe)
		delete(data.intrinsics)
		delete(data.declarations)
		delete(data.used_definitions)
		free(data, allocator)
		return nil, .Allocation_Failed
	}
	return Retained_Checker(data), .None
}

destroy_retained_checker :: proc(checker: ^Retained_Checker) {
	if checker == nil || checker^ == nil {return}
	data := (^Retained_Checker_Data)(checker^)
	for value in data.values[data.exact_bulk_count:] {
		if value.storage != nil {delete(value.storage, data.allocator)}
		if value.compound_elements != nil {delete(value.compound_elements, data.allocator)}
	}
	delete(data.exact_bulk_storage, data.allocator)
	delete(data.exact_bulk_elements, data.allocator)
	delete(data.values)
	delete(data.imports)
	delete(data.universe)
	delete(data.intrinsics)
	delete(data.declarations)
	delete(data.generic_declaration_index)
	delete(data.lexical_operands)
	delete(data.procedure_bodies)
	delete(data.nested_procedures)
	delete(data.global_procedures)
	delete(data.generic_parameters)
	delete(data.used_definitions)
	delete(data.resolved_entities)
	delete(data.parameter_defaults)
	delete(data.caller_expressions)
	delete(data.require_results_types)
	delete(data.inline_policies)
	delete(data.deferred_procedures)
	delete(data.procedure_links)
	delete(data.procedure_instrumentation)
	delete(data.procedure_optimizations)
	delete(data.procedure_cold)
	delete(data.program_obligations)
	delete(data.procedure_deprecations)
	delete(data.thread_local_variables)
	for cycle in data.type_cycles {delete(cycle.path, data.allocator)}
	delete(data.type_cycles)
	delete(data.type_path_frames)
	delete(data.entry_point_uses)
	free(data, data.allocator)
	checker^ = nil
}

@(private="package", require_results)
retained_store_exact :: proc(data: ^Retained_Checker_Data, symbol: Symbol_ID, value: Exact_Value, elements: []Exact_ID = nil) -> (Exact_ID, Error) {
	if u64(len(data.values)) >= u64(max(u32)) {return 0, .Too_Large}
	size := len(value.string_value)
	for part in value.components {
		if len(part.text) > max(int) - size {return 0, .Too_Large}
		size += len(part.text)
	}
	if !retained_reserve(&data.values, len(data.values) + 1) {return 0, .Allocation_Failed}
	storage: []u8
	if size > 0 {
		storage = make([]u8, size, data.allocator)
		if storage == nil {return 0, .Allocation_Failed}
	}
	owned_elements: []Exact_ID
	if len(elements) > 0 {
		owned_elements = make([]Exact_ID, len(elements), data.allocator)
		if owned_elements == nil {
			if storage != nil {delete(storage, data.allocator)}
			return 0, .Allocation_Failed
		}
		copy(owned_elements, elements)
	}
	owned := value
	at := copy(storage, value.string_value)
	owned.string_value = string(storage[:at]) if at > 0 else ""
	for part, i in value.components {
		end := at + copy(storage[at:], part.text)
		owned.components[i].text = string(storage[at:end]) if end > at else ""
		at = end
	}
	append(&data.values, Retained_Exact{symbol, owned, storage, owned_elements})
	return Exact_ID(len(data.values)), .None
}

@(require_results)
resolve_literal_declaration :: proc(checker: Retained_Checker, snapshot: source.Snapshot, tree: syntax.Tree, declaration: Collected_Declaration, number_reader: Number_Literal_Reader, text_reader: Text_Literal_Reader, digits, output: []u8, scratch: mem.Allocator) -> (id: Exact_ID, covered: bool, error: Error) {
	if checker == nil || number_reader.decode == nil || text_reader.decode == nil || scratch.procedure == nil {return 0, false, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, false, artifact_error}
	view, source_error := source.view(snapshot)
	root, root_error := syntax.node(tree, 1)
	node, node_error := syntax.node(tree, declaration.declaration)
	if source_error != .None || root_error != .None || node_error != .None ||
	   root.kind != .File || root.span.file != view.file || root.span.start != 0 ||
	   root.span.end != u64(len(view.text)) || declaration.file != view.file ||
	   node.kind != .Value_Declaration || declaration.symbol == 0 ||
	   u64(declaration.symbol) > u64(len(artifact.symbols)) || declaration.value_index < 0 {
		return 0, false, .Invalid_Value
	}
	symbol := artifact.symbols[int(declaration.symbol) - 1]
	if symbol.kind != .Constant || symbol.span.file != view.file {return 0, false, .Invalid_Symbol}
	name_count := 0
	name_matched := false
	has_type := false
	value_region := syntax.Node_ID(0)
	child, child_error := syntax.first_child(tree, declaration.declaration)
	if child_error != .None {return 0, false, .Invalid_Value}
	for child != 0 {
		part, part_error := syntax.node(tree, child)
		if part_error != .None {return 0, false, .Invalid_Value}
		#partial switch part.kind {
		case .Name:
			if name_count == declaration.value_index && part.span == symbol.span {name_matched = true}
			name_count += 1
		case .Type_Region:
			has_type = true
		case .Value_Region:
			value_region = child
		case:
			return 0, false, .Invalid_Value
		}
		child, child_error = syntax.next_sibling(tree, child)
		if child_error != .None {return 0, false, .Invalid_Value}
	}
	if !name_matched || value_region == 0 {return 0, false, .Invalid_Value}
	if has_type {return 0, false, .None}
	for prior, i in data.values {
		if prior.symbol == declaration.symbol {return Exact_ID(i + 1), true, .None}
	}
	list, list_error := syntax.first_child(tree, value_region)
	if list_error != .None || list == 0 {return 0, false, .Invalid_Value}
	list_node, list_node_error := syntax.node(tree, list)
	if list_node_error != .None || list_node.kind != .Expression_List {return 0, false, .Invalid_Value}
	expression, expression_error := syntax.first_child(tree, list)
	if expression_error != .None {return 0, false, .Invalid_Value}
	count := 0
	target := syntax.Node_ID(0)
	for expression != 0 {
		if count == declaration.value_index {target = expression}
		count += 1
		expression, expression_error = syntax.next_sibling(tree, expression)
		if expression_error != .None {return 0, false, .Invalid_Value}
	}
	if count != name_count || target == 0 {return 0, false, .None}
	expression_node, expression_node_error := syntax.node(tree, target)
	if expression_node_error != .None {return 0, false, .Invalid_Value}
	if expression_node.kind != .Literal_Expression ||
	   u64(expression_node.tokens.end) != u64(expression_node.tokens.start) + 1 {
		return 0, false, .None
	}
	token, token_error := syntax.token(tree, expression_node.tokens.start)
	if token_error != .None || token.span.file != view.file ||
	   token.span.end < token.span.start || token.span.end > u64(len(view.text)) {
		return 0, false, .Invalid_Value
	}
	number, is_number, decode_error := number_reader.decode(number_reader.user_data, token, digits)
	if decode_error != .None {return 0, false, decode_error}
	value: Exact_Value
	if is_number {
		has_decimal_point := false
		for byte in view.text[int(token.span.start):int(token.span.end)] {
			if byte == '.' {has_decimal_point = true; break}
		}
		value, error = exact_number(number, has_decimal_point, output, scratch)
		if error != .None {return 0, false, error}
	} else {
		decoded, is_text, text_error := text_reader.decode(text_reader.user_data, token, digits)
		if text_error != .None {return 0, false, text_error}
		if !is_text {return 0, false, .None}
		if decoded.has_errors || decoded.byte_count < 0 || decoded.byte_count > len(digits) {
			return 0, false, .Invalid_Value
		}
		#partial switch token.kind {
		case .Rune:
			value, error = exact_rune(decoded.rune_value, output)
			if error != .None {return 0, false, error}
		case .String, .Raw_String, .Multiline_String, .Multiline_Raw_String:
			value = exact_string(string(digits[:decoded.byte_count]))
		case:
			return 0, false, .Invalid_Value
		}
	}
	if value.kind == .Invalid {return 0, false, .None}
	if value.kind == .Complex || value.kind == .Quaternion {
		component_count := 2 if value.kind == .Complex else 4
		for part in value.components[:component_count] {
			if part.kind == .Invalid {return 0, false, .None}
		}
	}
	id, error = retained_store_exact(data, declaration.symbol, value)
	return id, error == .None, error
}

@(require_results)
retained_exact_format :: proc(checker: Retained_Checker, id: Exact_ID, string_limit: int, output: []u8, scratch: mem.Allocator) -> (string, Error) {
	if checker == nil || scratch.procedure == nil || string_limit < 0 {return "", .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	if id == 0 || u64(id) > u64(len(data.values)) {return "", .Invalid_Constant}
	return exact_format(data.values[int(id) - 1].value, string_limit, output, scratch)
}
