package semantic

import "../source"
import "../syntax"
import "core:mem"

@(private="package", require_results)
retained_generic_trial_table :: proc(destination: ^[dynamic]$T, entries: []T, allocator: mem.Allocator) -> bool {
	if len(entries) == 0 {return true}
	items, error := make([dynamic]T, 0, len(entries), allocator)
	if error != nil || cap(items) < len(entries) {delete(items); return false}
	delete(destination^)
	destination^ = items
	return fork_table(destination, entries)
}

@(private="package", require_results)
retained_generic_trial_values :: proc(to, from: ^Retained_Checker_Data) -> Error {
	storage_size, element_count := 0, 0
	for value in from.values {
		if len(value.storage) > max(int) - storage_size ||
		   len(value.compound_elements) > max(int) - element_count {return .Too_Large}
		storage_size += len(value.storage)
		element_count += len(value.compound_elements)
	}
	if element_count > max(int) / size_of(Exact_ID) {return .Too_Large}
	if !retained_reserve(&to.values, len(from.values)) {return .Allocation_Failed}
	if storage_size > 0 {
		to.exact_bulk_storage = make([]u8, storage_size, to.allocator)
		if to.exact_bulk_storage == nil {return .Allocation_Failed}
	}
	if element_count > 0 {
		to.exact_bulk_elements = make([]Exact_ID, element_count, to.allocator)
		if to.exact_bulk_elements == nil {return .Allocation_Failed}
	}
	storage_at, element_at := 0, 0
	for value in from.values {
		storage: []u8
		elements: []Exact_ID
		if len(value.storage) > 0 {
			storage = to.exact_bulk_storage[storage_at:storage_at + len(value.storage)]
			copy(storage, value.storage)
			storage_at += len(storage)
		}
		if len(value.compound_elements) > 0 {
			elements = to.exact_bulk_elements[element_at:element_at + len(value.compound_elements)]
			copy(elements, value.compound_elements)
			element_at += len(elements)
		}
		owned := value.value
		at := len(owned.string_value)
		owned.string_value = string(storage[:at]) if at > 0 else ""
		for part, i in owned.components {
			end := at + len(part.text)
			owned.components[i].text = string(storage[at:end]) if end > at else ""
			at = end
		}
		append(&to.values, Retained_Exact{value.symbol, owned, storage, elements})
		to.exact_bulk_count += 1
	}
	return .None
}

@(private="package", require_results)
retained_generic_trial_checker :: proc(original: Retained_Checker, artifact: Artifact, allocator: mem.Allocator) -> (Retained_Checker, Error) {
	if original == nil {return nil, .Invalid_Value}
	checker, error := create_retained_checker(artifact, allocator)
	if error != .None {return nil, error}
	keep := false
	defer if !keep {destroy_retained_checker(&checker)}
	from := (^Retained_Checker_Data)(original)
	to := (^Retained_Checker_Data)(checker)
	to.universe_scope, to.intrinsics_scope, to.builtin_package_scope =
		from.universe_scope, from.intrinsics_scope, from.builtin_package_scope
	to.active_declaration, to.conditional_epoch = from.active_declaration, from.conditional_epoch
	to.global_procedures_enabled = from.global_procedures_enabled
	to.intrinsic_atomic_order_symbol, to.intrinsic_atomic_order_type = from.intrinsic_atomic_order_symbol, from.intrinsic_atomic_order_type
	if value_error := retained_generic_trial_values(to, from); value_error != .None {return nil, value_error}
	if !retained_generic_trial_table(&to.imports, from.imports[:], allocator) ||
	   !retained_generic_trial_table(&to.universe, from.universe[:], allocator) ||
	   !retained_generic_trial_table(&to.intrinsics, from.intrinsics[:], allocator) ||
	   !retained_generic_trial_table(&to.declarations, from.declarations[:], allocator) ||
	   !retained_generic_trial_table(&to.type_path_frames, from.type_path_frames[:], allocator) ||
	   !retained_generic_trial_table(&to.lexical_operands, from.lexical_operands[:], allocator) ||
	   !retained_generic_trial_table(&to.procedure_bodies, from.procedure_bodies[:], allocator) ||
	   !retained_generic_trial_table(&to.nested_procedures, from.nested_procedures[:], allocator) ||
	   !retained_generic_trial_table(&to.global_procedures, from.global_procedures[:], allocator) ||
	   !retained_generic_trial_table(&to.generic_parameters, from.generic_parameters[:], allocator) ||
	   !retained_generic_trial_table(&to.used_definitions, from.used_definitions[:], allocator) ||
	   !retained_generic_trial_table(&to.resolved_entities, from.resolved_entities[:], allocator) ||
	   !retained_generic_trial_table(&to.parameter_defaults, from.parameter_defaults[:], allocator) ||
	   !retained_generic_trial_table(&to.caller_expressions, from.caller_expressions[:], allocator) ||
	   !retained_generic_trial_table(&to.require_results_types, from.require_results_types[:], allocator) ||
	   !retained_generic_trial_table(&to.inline_policies, from.inline_policies[:], allocator) ||
	   !retained_generic_trial_table(&to.deferred_procedures, from.deferred_procedures[:], allocator) ||
	   !retained_generic_trial_table(&to.procedure_links, from.procedure_links[:], allocator) ||
	   !retained_generic_trial_table(&to.procedure_instrumentation, from.procedure_instrumentation[:], allocator) ||
	   !retained_generic_trial_table(&to.procedure_optimizations, from.procedure_optimizations[:], allocator) ||
	   !retained_generic_trial_table(&to.procedure_cold, from.procedure_cold[:], allocator) ||
	   !retained_generic_trial_table(&to.procedure_deprecations, from.procedure_deprecations[:], allocator) ||
	   !retained_generic_trial_table(&to.thread_local_variables, from.thread_local_variables[:], allocator) ||
	   !retained_generic_trial_table(&to.entry_point_uses, from.entry_point_uses[:], allocator) {
		return nil, .Allocation_Failed
	}
	keep = true
	return checker, .None
}

@(private="package", require_results)
retained_generic_trial_operand :: proc(input: Retained_Check_Input, id: syntax.Node_ID, report: ^Uncovered_Report, arguments: []Retained_Group_Argument = nil) -> (Retained_Operand, Error) {
	if arguments != nil {
		value, found := retained_group_argument(arguments, id)
		if !found {return {}, .Uncovered_Construct}
		return value, .None
	}
	inner, node, shape_error := retained_builtin_unparen(input.tree, id)
	if shape_error != .None {return {}, shape_error}
	if node.kind == .Literal_Expression {
		argument := input
		argument.node = inner
		return check_retained_expression(argument, report)
	}
	if node.kind != .Identifier_Expression || input.conditional_lookup_guard {
		return {}, .Uncovered_Construct
	}
	view, view_error := source.view(input.snapshot)
	if view_error != .None || node.span.file != view.file || node.span.end < node.span.start ||
	   node.span.end > u64(len(view.text)) {return {}, .Invalid_Value}
	symbol, lookup_error := retained_lookup_checked(input, view.text[int(node.span.start):int(node.span.end)], report)
	if lookup_error == .Unresolved {return {}, .Uncovered_Construct}
	if lookup_error != .None {return {}, lookup_error}
	data := (^Retained_Checker_Data)(input.checker)
	_, universe_error := retained_universe_operand(input.checker, symbol)
	_, resolved_error := retained_resolved_entity(input.checker, symbol)
	_, lexical_error := retained_lexical_operand(input.checker, input.scope, symbol)
	_, generic_error := retained_generic_parameter_operand(data, symbol)
	if universe_error != .None && resolved_error != .None && lexical_error != .None && generic_error != .None {
		if universe_error != .Unresolved {return {}, universe_error}
		if resolved_error != .Unresolved {return {}, resolved_error}
		if lexical_error != .Unresolved && lexical_error != .Invalid_Kind {return {}, lexical_error}
		if generic_error != .Unresolved {return {}, generic_error}
		return {}, .Uncovered_Construct
	}
	argument := input
	argument.node = inner
	return check_retained_expression(argument, report)
}

@(private="package", require_results)
retained_generic_group_trial :: proc(input: Retained_Check_Input, signature: Type_ID, first: syntax.Node_ID, arguments: []Retained_Group_Argument = nil) -> (bool, i64, Error) {
	original := (^Retained_Checker_Data)(input.checker)
	checkpoint := retained_generic_checkpoint(input.checker)
	defer retained_generic_rollback(input.checker, checkpoint)
	trial := input
	trial.diagnostics, trial.file_reader, trial.retention_owner = nil, {}, 0
	fork := original.artifact
	report: Uncovered_Report
	artifact, artifact_error := artifact_data(fork)
	if artifact_error != .None {return false, 0, artifact_error}
	base, base_error := type_identity(fork, signature)
	if base_error != .None {return false, 0, base_error}
	info := artifact.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc || info.retained_proc_variadic ||
	   info.retained_proc_optional || info.retained_proc_diverging {
		return false, 0, .Uncovered_Construct
	}
	for feature in artifact.proc_target_features {
		if feature.procedure == base {return false, 0, .Uncovered_Construct}
	}
	supported, signature_error := retained_call_signature_supported(trial, info.params, info.results, true)
	if signature_error != .None {return false, 0, signature_error}
	if !supported {return false, 0, .Uncovered_Construct}
	path: [65]Type_ID
	if !retained_type_proven(artifact, base, &path, 0) {return false, 0, .Uncovered_Construct}
	_, obligations_known := retained_generic_self_cycle(trial, artifact, base, 0, &path, 0)
	if !obligations_known {return false, 0, .Uncovered_Construct}
	parameter_count := 0
	for parameter in artifact.symbols {
		if parameter.scope == info.params {parameter_count += 1}
	}
	count, positional_count := 0, 0
	named := false
	for argument := first; argument != 0; {
		node, node_error := syntax.node(input.tree, argument)
		if node_error != .None {return false, 0, .Invalid_Value}
		if node.kind == .Named_Argument {
			named = true
		} else {
			if named || node.kind == .Spread_Argument {return false, 0, .Uncovered_Construct}
			positional_count += 1
		}
		count += 1
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return false, 0, .Invalid_Value}
		argument = next
	}
	if count != parameter_count {return false, 0, .None}
	argument := first
	score: i64
	parameter_index := 0
	for parameter in artifact.symbols {
		if parameter.scope != info.params {continue}
		actual_argument := argument
		if named {
			if parameter_index < positional_count {
				positional_argument, positional_error := retained_generic_call_positional_argument(input, first, parameter_index)
				if positional_error != .None {return false, 0, positional_error}
				actual_argument = positional_argument
			} else {
				name := member_name(artifact, parameter)
				if name == "" || name == "_" {return false, 0, .None}
				matched_argument, match_error := retained_generic_call_named_argument(input, first, name)
				if match_error == .Uncovered_Construct {return false, 0, .None}
				if match_error != .None {return false, 0, match_error}
				if matched_argument == 0 {return false, 0, .None}
				actual_argument = matched_argument
			}
		}
		parameter_index += 1
		parameter_base, parameter_base_error := retained_underlying_type(fork, parameter.type)
		if parameter_base_error != .None {return false, 0, parameter_base_error}
		parameter_info, parameter_info_error := type_info(fork, parameter_base)
		if parameter_info_error != .None {return false, 0, parameter_info_error}
		pointer_parameter := parameter_info.kind == .Pointer || parameter_info.kind == .Multi_Pointer ||
		                     retained_legacy_basic(parameter_info) == .Rawptr
		if pointer_parameter {
			if parameter.any_int {return false, 0, .Uncovered_Construct}
			trial.expected_type = parameter.type
			value, value_error := retained_generic_trial_operand(trial, actual_argument, &report, arguments)
			if value_error != .None {return false, 0, value_error}
			if value.mode != .Value && value.mode != .Variable {return false, 0, .Uncovered_Construct}
			source_base, source_error := retained_underlying_type(fork, value.type)
			if source_error != .None {return false, 0, source_error}
			source_info, source_info_error := type_info(fork, source_base)
			if source_info_error != .None {return false, 0, source_info_error}
			if source_info.kind != .Pointer && source_info.kind != .Multi_Pointer &&
			   retained_legacy_basic(source_info) != .Rawptr {return false, 0, .Uncovered_Construct}
			relation, relation_error := retained_type_assignment_relation(fork, value.type, parameter.type)
			if relation_error != .None {return false, 0, relation_error}
			distance: i64
			#partial switch relation.kind {
			case .Identity: distance = 0
			case .Cross_Pointer: distance = 4
			case .Pointer_To_Raw: distance = 5
			case .Not_Assignable: return false, 0, .None
			case: return false, 0, .Uncovered_Construct
			}
			if score > max(i64) - 301 {return false, 0, .Too_Large}
			score += 301 - distance * distance
			next, next_error := syntax.next_sibling(input.tree, argument)
			if next_error != .None {return false, 0, .Invalid_Value}
			argument = next
			continue
		}
		if parameter_info.kind != .Basic {
			if parameter.any_int {return false, 0, .Uncovered_Construct}
			trial.expected_type = parameter.type
			value, value_error := retained_generic_trial_operand(trial, actual_argument, &report, arguments)
			if value_error != .None {return false, 0, value_error}
			if value.mode != .Value && value.mode != .Variable && value.mode != .Constant {
				return false, 0, .Uncovered_Construct
			}
			equal, equal_error := types_equal(fork, value.type, parameter.type)
			if equal_error != .None {return false, 0, equal_error}
			if !equal {
				source_base, source_error := retained_underlying_type(fork, value.type)
				if source_error != .None {return false, 0, source_error}
				source_info, source_info_error := type_info(fork, source_base)
				if source_info_error != .None {return false, 0, source_info_error}
				if parameter_info.kind == .Slice &&
				   (source_info.kind == .Slice || source_info.kind == .Basic &&
				    source_info.basic.untyped != .Nil && source_info.basic.untyped != .Uninit) {
					return false, 0, .None
				}
				return false, 0, .Uncovered_Construct
			}
			if score > max(i64) - 301 {return false, 0, .Too_Large}
			score += 301
			next, next_error := syntax.next_sibling(input.tree, argument)
			if next_error != .None {return false, 0, .Invalid_Value}
			argument = next
			continue
		}
		destination, destination_error := retained_basic_info(fork, parameter.type)
		if destination_error == .Invalid_Kind {return false, 0, .Uncovered_Construct}
		if destination_error != .None {return false, 0, destination_error}
		destination_class, destination_class_error := retained_value_class(fork, parameter.type)
		if destination_class_error == .Invalid_Kind {return false, 0, .Uncovered_Construct}
		if destination_class_error != .None {return false, 0, destination_class_error}
		if destination.untyped != .Invalid ||
		   (destination_class != .Bool && destination_class != .Integer && destination_class != .Float &&
		    !(destination_class == .String && destination.typed == .String)) {
			return false, 0, .Uncovered_Construct
		}
		trial.expected_type = parameter.type
		value, value_error := retained_generic_trial_operand(trial, actual_argument, &report, arguments)
		if value_error != .None {return false, 0, value_error}
		if value.mode != .Value && value.mode != .Variable && value.mode != .Constant {return false, 0, .Uncovered_Construct}
		actual, actual_error := retained_basic_info(fork, value.type)
		if actual_error == .Invalid_Kind {return false, 0, .Uncovered_Construct}
		if actual_error != .None {return false, 0, actual_error}
		class, class_error := retained_value_class(fork, value.type)
		if class_error == .Invalid_Kind {return false, 0, .Uncovered_Construct}
		if class_error != .None {return false, 0, class_error}
		if class != .Bool && class != .Integer && class != .Float &&
		   !(class == .String && (actual.typed == .String || actual.untyped == .String)) {
			return false, 0, .Uncovered_Construct
		}
		if actual.untyped != .Invalid {
			if value.mode != .Constant {return false, 0, .Uncovered_Construct}
			if class == .Bool && destination_class == .Integer {
				if value.exact == 0 || u64(value.exact) > u64(len(original.values)) ||
				   original.values[int(value.exact) - 1].value.kind != .Bool {
					return false, 0, .Uncovered_Construct
				}
				if score > max(i64) - 292 {return false, 0, .Too_Large}
				score += 292
				next, next_error := syntax.next_sibling(input.tree, argument)
				if next_error != .None {return false, 0, .Invalid_Value}
				argument = next
				continue
			}
			if (class == .Bool) != (destination_class == .Bool) {return false, 0, .None}
			_, conversion_error := retained_convert_to_typed(trial, value, parameter.type)
			if conversion_error == .Overflow {return false, 0, .None}
			if conversion_error == .Invalid_Kind || conversion_error == .Invalid_Value || conversion_error == .Truncates {
				return false, 0, .Uncovered_Construct
			}
			if conversion_error != .None {return false, 0, conversion_error}
			default_type, default_error := retained_default_type(fork, value.type)
			if default_error != .None {return false, 0, default_error}
			default_match, match_error := types_equal(fork, default_type, parameter.type)
			if match_error != .None {return false, 0, match_error}
			distance := i64(3)
			if class == destination_class {
				distance = 1 if default_match else 2
			}
			if score > max(i64) - 301 {return false, 0, .Too_Large}
			score += 301 - distance * distance
			next, next_error := syntax.next_sibling(input.tree, argument)
			if next_error != .None {return false, 0, .Invalid_Value}
			argument = next
			continue
		}
		equal, equal_error := types_equal(fork, value.type, parameter.type)
		if equal_error != .None {return false, 0, equal_error}
		if !equal {
			matched, match_error := retained_call_argument_matches(trial, value, parameter.type, parameter.any_int)
			if match_error != .None {return false, 0, match_error}
			if !matched {return false, 0, .None}
			if score > max(i64) - 201 {return false, 0, .Too_Large}
			score += 201
			next, next_error := syntax.next_sibling(input.tree, argument)
			if next_error != .None {return false, 0, .Invalid_Value}
			argument = next
			continue
		}
		if score > max(i64) - 301 {return false, 0, .Too_Large}
		score += 301
		next, next_error := syntax.next_sibling(input.tree, argument)
		if next_error != .None {return false, 0, .Invalid_Value}
		argument = next
	}
	return true, score, .None
}
