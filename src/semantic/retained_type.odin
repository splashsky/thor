package semantic

import "../source"
import "../syntax"
import "../target"

@(private="package")
Retained_Type_Frame :: struct {
	kind: syntax.Kind,
	node: syntax.Node_ID,
	value: syntax.Node_ID,
	key: Type_ID,
	members: Scope_ID,
	results: Scope_ID,
	result_list: syntax.Node_ID,
	bit_set_interval: syntax.Node_ID,
	invalid_union_nil: bool,
	invalid_aggregate: bool,
	invalid_procedure: bool,
	in_results: bool,
	enclosing_scope: Scope_ID,
	enclosing_context: Retained_Context_Availability,
	enclosing_signature_scope: Scope_ID,
	convention: string,
	part_variadic: bool,
	part_c_vararg: bool,
	part_any_int: bool,
	inferred_default: Retained_Operand,
	variadic_index: int,
	c_vararg: bool,
	diverging: bool,
	optional: Retained_Proc_Optional,
	allocator_error_type: Type_ID,
	nil_policy: Nil_Policy,
	alignment: u64,
	struct_tags: Retained_Struct_Tags,
	count: u64,
	columns: u64,
	row_major: bool,
	simd: bool,
	soa: bool,
	sparse: bool,
	range: bool,
	lower, upper: i64,
}

@(private="package")
Retained_Type_Path_Frame :: struct {
	kind: syntax.Kind,
	key: Type_ID,
	count: u64,
}

@(private="package")
retained_type_path_indirection :: proc "contextless" (frames: []Retained_Type_Frame) -> (indirect, known: bool) {
	known = true
	for frame in frames {
		#partial switch frame.kind {
		case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type, .Procedure_Type:
			indirect = true
		case .Map_Type:
			if frame.key == 0 {known = false} else {indirect = true}
		case .Struct_Type, .Union_Type, .Array_Type:
		case: known = false
		}
	}
	return
}

@(private="package", require_results)
retained_type_path_reentry :: proc(data: ^Retained_Checker_Data, target: int, frames: []Retained_Type_Frame) -> (indirect, known: bool, error: Error) {
	indirect, known = retained_type_path_indirection(frames)
	if !known {return false, false, .None}
	cursor := data.active_declaration
	for steps := 0; cursor != target + 1; steps += 1 {
		if cursor <= 0 || cursor > len(data.declarations) || steps >= len(data.declarations) {return false, false, .Invalid_Value}
		entry := data.declarations[cursor - 1]
		if entry.state != .Resolving || !entry.type_parent_known {return false, false, .None}
		indirect = indirect || entry.type_parent_indirect
		cursor = entry.parent
	}
	return indirect, true, .None
}

@(private="package", require_results)
retained_provisional_type_alias :: proc(input: Retained_Check_Input, index: int) -> (Type_ID, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	if index < 0 || index >= len(data.declarations) {return 0, .Invalid_Value}
	anchor := -1
	cursor := data.active_declaration - 1
	for steps := 0; cursor != index; steps += 1 {
		if cursor < 0 || cursor >= len(data.declarations) || steps >= len(data.declarations) {return 0, .Invalid_Value}
		entry := data.declarations[cursor]
		if entry.state != .Resolving || !entry.type_parent_known {return 0, .None}
		if entry.named_type_owner != 0 {anchor = cursor}
		cursor = entry.parent - 1
	}
	if anchor < 0 {return 0, .None}
	cursor = anchor
	for cursor != index {
		entry := data.declarations[cursor]
		start, count := entry.type_parent_frame_start, entry.type_parent_frame_count
		if start < 0 || count < 0 || start > len(data.type_path_frames) ||
		   count > len(data.type_path_frames) - start {return 0, .Invalid_Value}
		for frame in data.type_path_frames[start:start + count] {
			#partial switch frame.kind {
			case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
			case .Array_Type:
				if frame.key != 0 {return 0, .None}
			case .Map_Type:
				if frame.key == 0 {return 0, .None}
				covered, key_error := retained_map_key_covered(data.artifact, frame.key, input.description)
				if key_error == .Invalid_Kind || key_error == .Invalid_Type ||
				   key_error == .Unresolved || key_error == .Uncovered_Construct {
					return 0, .None
				}
				if key_error != .None {return 0, key_error}
				if !covered {return 0, .None}
			case:
				return 0, .None
			}
		}
		cursor = entry.parent - 1
	}
	result := data.declarations[anchor].named_type_owner
	cursor = anchor
	for cursor != index {
		entry := data.declarations[cursor]
		start, count := entry.type_parent_frame_start, entry.type_parent_frame_count
		for i := start + count; i > start; {
			i -= 1
			frame := data.type_path_frames[i]
			error: Error
			#partial switch frame.kind {
			case .Pointer_Type: result, error = artifact_pointer(data.artifact, result)
			case .Multi_Pointer_Type: result, error = artifact_multi_pointer(data.artifact, result)
			case .Slice_Type: result, error = artifact_slice(data.artifact, result)
			case .Dynamic_Array_Type: result, error = retained_dynamic_array(data.artifact, result)
			case .Array_Type: result, error = artifact_array(data.artifact, result, frame.count)
			case .Map_Type: result, error = artifact_map(data.artifact, frame.key, result)
			case: return 0, .Invalid_Value
			}
			if error != .None {return 0, error}
		}
		cursor = entry.parent - 1
	}
	return result, .None
}

@(private="package", require_results)
retained_resolve_type :: proc(
	original: Retained_Check_Input, report: ^Uncovered_Report,
	inferred_array: syntax.Node_ID = 0, inferred_count: u64 = 0,
) -> (Type_ID, Error) {
	input := original
	_, input_error := retained_check_node(input, report)
	if input_error != .None {return 0, input_error}
	if input.node != input.named_enum_root {
		input.named_enum_owner = 0
		input.named_enum_root = 0
	}
	data := (^Retained_Checker_Data)(input.checker)
	_, artifact_error := artifact_writable(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	view, view_error := source.view(input.snapshot)
	if view_error != .None {return 0, .Invalid_Value}
	frames := make([dynamic]Retained_Type_Frame, 0, 0, input.scratch)
	defer delete(frames)
	cycles := make([dynamic]syntax.Node_ID, 0, 0, input.scratch)
	defer delete(cycles)
	recovery_type := Type_ID(0)
	diagnostic_snapshot := Retained_Diagnostic_Sink{}
	if input.diagnostics != nil {
		diagnostic_snapshot = input.diagnostics^
	}
	complete := false
	defer if !complete && len(cycles) != 0 && input.diagnostics != nil && !input.diagnostics.budget_stopped {
		input.diagnostics.message_count = diagnostic_snapshot.message_count
		input.diagnostics.label_count = diagnostic_snapshot.label_count
		input.diagnostics.note_count = diagnostic_snapshot.note_count
		input.diagnostics.text_count = diagnostic_snapshot.text_count
		input.diagnostics.error_count = diagnostic_snapshot.error_count
	}
	current := input.node
	result := Type_ID(0)
	for {
		if result != 0 {
			if len(frames) == 0 {
				complete = true
				return result, .None
			}
			frame := &frames[len(frames) - 1]
			if frame.kind == .Map_Type && frame.key == 0 {
				frame.key = result
				current = frame.value
				result = 0
				continue
			}
			if frame.kind == .Bit_Set_Type && !frame.range && frame.key == 0 {
				element_input := input
				element_input.node = frame.bit_set_interval
				recovery, invalid, element_error := retained_bit_set_invalid_element(element_input, frame.bit_set_interval, result, report)
				if element_error != .None {return 0, element_error}
				if invalid {
					result = recovery
					resize(&frames, len(frames) - 1)
					continue
				}
				if frame.value != 0 {
					frame.key = result
					current = frame.value
					result = 0
					continue
				}
			}
			error: Error
			#partial switch frame.kind {
			case .Pointer_Type: result, error = artifact_pointer(data.artifact, result)
			case .Multi_Pointer_Type: result, error = artifact_multi_pointer(data.artifact, result)
			case .Slice_Type: result, error = artifact_slice(data.artifact, result)
			case .Dynamic_Array_Type: result, error = retained_dynamic_array(data.artifact, result)
			case .Fixed_Dynamic_Array_Type: result, error = retained_fixed_dynamic_array(data.artifact, result, frame.count)
			case .Array_Type:
				if frame.key == 0 {
					result, error = artifact_array(data.artifact, result, frame.count)
				} else {
					result, error = retained_enumerated_array(data.artifact, result, frame.key, input.scratch, frame.sparse)
					if error == .Invalid_Kind || error == .Invalid_Value || error == .Invalid_Type ||
					   error == .Overflow || error == .Uncovered_Construct {
						uncovered := input
						uncovered.node = frame.node
						return 0, retained_uncovered_node(uncovered, report)
					}
				}
			case .Matrix_Type:
				if !retained_matrix_element_proven((^Artifact_Data)(data.artifact), result) {
					error = retained_matrix_element_diagnostic(input, frame.node, result, report)
					if error != .None {return 0, error}
					result, error = append_type((^Artifact_Data)(data.artifact), Type_Info{
						kind = .Matrix, elem_a = result, rows = frame.count, cols = frame.columns,
						retained_matrix = true,
					})
				} else if frame.count == 0 || frame.columns == 0 || frame.count > 64 || frame.columns > 64 ||
				   frame.count * frame.columns > 64 {
					result, error = append_type((^Artifact_Data)(data.artifact), Type_Info{
						kind = .Matrix, elem_a = result, rows = frame.count, cols = frame.columns,
						retained_matrix = true,
					})
				} else {
					result, error = retained_matrix_type(data.artifact, result, frame.count, frame.columns, false)
				}
				if error == .Invalid_Kind || error == .Invalid_Value || error == .Invalid_Type {
					uncovered := input
					uncovered.node = frame.node
					return 0, retained_uncovered_node(uncovered, report)
				}
			case .Type_Directive:
				info, info_error := type_info(data.artifact, result)
				if info_error != .None {return 0, info_error}
				if frame.soa {
					if info.kind == .Array || info.kind == .Slice || info.kind == .Dynamic_Array {
						invalid, invalid_error := retained_soa_invalid_element(input, frame.node, frame.value, info.elem_a, report)
						if invalid_error != .None {return 0, invalid_error}
						if invalid {
							resize(&frames, len(frames) - 1)
							continue
						}
						allocator_type := Type_ID(0)
						if info.kind == .Dynamic_Array {
							allocator_error: Error
							allocator_type, allocator_error = retained_runtime_type(input, .Allocator)
							if allocator_error != .None {
								uncovered := input
								uncovered.node = frame.node
								return 0, retained_uncovered_node(uncovered, report)
							}
						}
						result, error = retained_soa_type(
							data.artifact, info.elem_a, info.count, info.kind == .Slice,
							input.scratch, info.kind == .Dynamic_Array, allocator_type,
						)
						if error == .Invalid_Kind || error == .Invalid_Value || error == .Invalid_Type ||
						   error == .Invalid_Scope || error == .Dangling_Reference {
							uncovered := input
							uncovered.node = frame.node
							return 0, retained_uncovered_node(uncovered, report)
						}
					} else if info.kind == .Pointer {
						result, error = retained_soa_pointer(data.artifact, info.elem_a)
						if error == .Invalid_Kind || error == .Invalid_Type {
							uncovered := input
							uncovered.node = frame.node
							return 0, retained_uncovered_node(uncovered, report)
						}
					} else if info.kind != .SOA_Pointer && !info.retained_soa {
						uncovered := input
						uncovered.node = frame.node
						return 0, retained_uncovered_node(uncovered, report)
					}
				} else if frame.sparse {
					if info.kind != .Enumerated_Array || !info.retained_enum_array_sparse {
						uncovered := input
						uncovered.node = frame.node
						return 0, retained_uncovered_node(uncovered, report)
					}
				} else if frame.simd {
					if info.kind == .Array {
						valid, valid_error := retained_simd_element_valid(data.artifact, info.elem_a)
						if valid_error != .None {return 0, valid_error}
						if !valid {
							error = retained_simd_element_diagnostic(input, frame.node, frame.value, info.elem_a, report)
							if error != .None {return 0, error}
							resize(&frames, len(frames) - 1)
							continue
						}
						if info.count == 0 || info.count & (info.count - 1) != 0 {
							error = retained_simd_count_diagnostic(input, frame.node, frame.value, info.count, false, report)
							if error != .None {return 0, error}
							resize(&frames, len(frames) - 1)
							continue
						}
						if info.count > 64 {
							error = retained_simd_count_diagnostic(input, frame.node, frame.value, info.count, true, report)
							if error != .None {return 0, error}
							result, error = append_type((^Artifact_Data)(data.artifact), Type_Info{
								kind = .SIMD, elem_a = info.elem_a, count = info.count,
							})
							if error != .None {return 0, error}
							resize(&frames, len(frames) - 1)
							continue
						}
						result, error = retained_simd_type(data.artifact, info.elem_a, info.count)
						if error == .Invalid_Kind || error == .Invalid_Value || error == .Invalid_Type {
							uncovered := input
							uncovered.node = frame.node
							return 0, retained_uncovered_node(uncovered, report)
						}
					} else if info.kind != .SIMD {
						uncovered := input
						uncovered.node = frame.node
						return 0, retained_uncovered_node(uncovered, report)
					}
				} else {
					if info.kind != .Matrix || !info.retained_matrix {
						uncovered := input
						uncovered.node = frame.node
						return 0, retained_uncovered_node(uncovered, report)
					}
					if !retained_matrix_element_proven((^Artifact_Data)(data.artifact), info.elem_a) ||
					   info.rows == 0 || info.cols == 0 || info.rows > 64 || info.cols > 64 ||
					   info.rows * info.cols > 64 {
						result, error = append_type((^Artifact_Data)(data.artifact), Type_Info{
							kind = .Matrix, elem_a = info.elem_a, rows = info.rows, cols = info.cols,
							matrix_row_major = frame.row_major, retained_matrix = true,
						})
					} else {
						result, error = retained_matrix_type(data.artifact, info.elem_a, info.rows, info.cols, frame.row_major)
					}
				}
			case .Enum_Type:
				enum_input := input
				enum_input.node = frame.node
				result, error = retained_enum_fields(enum_input, frame.value, result, report)
			case .Bit_Field_Type:
				field_input := input
				field_input.node = frame.node
				result, error = retained_bit_field_fields(field_input, frame.value, result, report)
			case .Bit_Set_Type:
				if frame.range {
					if !retained_bit_field_backing_proven((^Artifact_Data)(data.artifact), result) {
						backing_input := input
						backing_input.node = frame.node
						result, error = retained_range_bit_set_invalid_backing(backing_input, frame.value, result, report)
					} else if frame.lower < 0 {
						backing_input := input
						backing_input.node = frame.bit_set_interval
						result, error = retained_range_bit_set_negative(backing_input, frame.bit_set_interval, frame.lower, report)
					} else {
						result, error = retained_range_bit_set(data.artifact, frame.key, result, frame.lower, frame.upper, input.description)
					}
				} else {
					element := frame.key if frame.key != 0 else result
					backing := result if frame.key != 0 else Type_ID(0)
					if backing != 0 && !retained_bit_field_backing_proven((^Artifact_Data)(data.artifact), backing) {
						backing_input := input
						backing_input.node = frame.value
						result, error = retained_range_bit_set_invalid_backing(backing_input, frame.value, backing, report)
					} else if backing != 0 {
						element_input := input
						element_input.node = frame.bit_set_interval
						recovery, negative, negative_error := retained_enum_bit_set_negative(element_input, frame.bit_set_interval, element, report)
						if negative_error != .None {return 0, negative_error}
						if negative {
							result = recovery
						} else {
							result, error = retained_enum_bit_set(data.artifact, element, backing, input.description, input.scratch)
						}
					} else {
						result, error = retained_enum_bit_set(data.artifact, element, backing, input.description, input.scratch)
						if error == .Too_Small {
							element_input := input
							element_input.node = frame.bit_set_interval
							result, error = retained_enum_bit_set_negative_capacity(element_input, frame.bit_set_interval, element, report)
						}
					}
				}
				if error == .Invalid_Type || error == .Invalid_Kind || error == .Invalid_Value ||
				   error == .Overflow || error == .Too_Small || error == .Truncates {
					uncovered := input
					uncovered.node = frame.node
					return 0, retained_uncovered_node(uncovered, report)
				}
			case .Union_Type:
				variant_node, variant_node_error := syntax.node(input.tree, frame.value)
				if variant_node_error != .None {return 0, .Invalid_Value}
				cyclic_variant, cycle_error := retained_self_cycle_variant(input.tree, frame.value, cycles[:])
				if cycle_error != .None {return 0, cycle_error}
				duplicate := false
				if cyclic_variant {
					if frame.nil_policy != .Tagged || frame.alignment != 0 || frame.invalid_aggregate {
						uncovered := input
						uncovered.node = frame.value
						return 0, retained_uncovered_node(uncovered, report)
					}
				} else {
					variant_input := input
					variant_input.node = frame.value
					variant_error: Error
					duplicate, variant_error = retained_union_duplicate_variant(variant_input, frame.members, result, report, recovery_type)
					if variant_error != .None {return 0, variant_error}
					if duplicate {
						frame.invalid_aggregate = true
					} else {
						variant_error = retained_union_add(data.artifact, frame.members, result, variant_node.span)
						if variant_error == .Invalid_Value || variant_error == .Invalid_Type ||
						   variant_error == .Dangling_Reference {
							return 0, retained_uncovered_node(variant_input, report)
						}
						if variant_error != .None {return 0, variant_error}
					}
				}
				if frame.nil_policy == .Shared_Nil && !duplicate {
					has_nil, nil_error := retained_nilable_data((^Artifact_Data)(data.artifact), result)
					if nil_error == .Invalid_Kind || nil_error == .Invalid_Type {
						uncovered := input
						uncovered.node = frame.value
						return 0, retained_uncovered_node(uncovered, report)
					}
					if nil_error != .None {return 0, nil_error}
					if !has_nil {
						variant_input := input
						variant_input.node = frame.value
						diagnostic_error := retained_union_shared_nil_diagnostic(variant_input, result, variant_node.span, report)
						if diagnostic_error != .None {return 0, diagnostic_error}
						frame.invalid_union_nil = true
					}
				}
				next, next_error := syntax.next_sibling(input.tree, frame.value)
				if next_error != .None {return 0, .Invalid_Value}
				if next != 0 {
					frame.value = next
					current = next
					result = 0
					continue
				}
				if frame.nil_policy == .No_Nil && !frame.invalid_union_nil && count_variants((^Artifact_Data)(data.artifact), frame.members) < 2 {
					operator, operator_error := syntax.first_child(input.tree, frame.node)
					if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
					diagnostic_error := retained_union_no_nil_diagnostic(input, frame.node, operator, false, report)
					if diagnostic_error != .None {return 0, diagnostic_error}
					frame.invalid_union_nil = true
				}
				result, error = retained_union_type(data.artifact, frame.members, frame.nil_policy, frame.alignment, input.description, frame.invalid_union_nil)
				if error == .None && frame.invalid_aggregate {
					(^Artifact_Data)(data.artifact).types[int(result) - 1].retained_aggregate_invalid = true
				}
				if error == .Invalid_Value || error == .Invalid_Kind || error == .Invalid_Type || error == .Dangling_Reference || error == .Overflow {
					uncovered := input
					uncovered.node = frame.node
					return 0, retained_uncovered_node(uncovered, report)
				}
			case .Procedure_Type:
				if frame.part_variadic {
					next, next_error := syntax.next_sibling(input.tree, frame.value)
					if next_error != .None {return 0, .Invalid_Value}
					if frame.in_results || frame.variadic_index >= 0 {
						uncovered := input
						uncovered.node = frame.value
						return 0, retained_uncovered_node(uncovered, report)
					}
					artifact := (^Artifact_Data)(data.artifact)
					frame.variadic_index = 0
					for symbol in artifact.symbols {
						if symbol.scope == frame.members {frame.variadic_index += 1}
					}
					frame.c_vararg = frame.part_c_vararg
					if frame.c_vararg && (next != 0 || frame.convention == "" || frame.convention == "contextless") {
						diagnostic_error := retained_proc_c_vararg_diagnostic(input, frame.value, next != 0, report)
						if diagnostic_error != .None {return 0, diagnostic_error}
						frame.c_vararg = false
						frame.invalid_procedure = true
					}
					result, error = artifact_slice(data.artifact, result)
					if error != .None {return 0, error}
				}
				before := 0
				if input.diagnostics != nil {before = input.diagnostics.message_count}
				part_error := retained_proc_part_add(input, frame.members, frame.results, frame.value, frame.in_results, result, frame.part_any_int, report, frame.inferred_default)
				if part_error != .None {return 0, part_error}
				if input.diagnostics != nil && input.diagnostics.message_count != before {frame.invalid_procedure = true}
				next, next_error := syntax.next_sibling(input.tree, frame.value)
				if next_error != .None {return 0, .Invalid_Value}
				if next == 0 && !frame.in_results && frame.result_list != 0 {
					next, next_error = syntax.first_child(input.tree, frame.result_list)
					if next_error != .None {return 0, .Invalid_Value}
					frame.in_results = true
					input.scope = frame.results
				}
				if next != 0 {
					part, type_error := retained_proc_part_type(input, next, frame.in_results, report)
					if type_error != .None {return 0, type_error}
					if part.no_broadcast {
						uncovered := input
						uncovered.node = next
						return 0, retained_uncovered_node(uncovered, report)
					}
					if frame.in_results {
						before_names := 0
						if input.diagnostics != nil {before_names = input.diagnostics.message_count}
						name_error := retained_proc_result_name_diagnostics(input, next, report)
						if name_error != .None {return 0, name_error}
						if input.diagnostics != nil && input.diagnostics.message_count != before_names {frame.invalid_procedure = true}
					}
					if !frame.in_results && frame.variadic_index >= 0 && part.default_node == 0 {
						uncovered := input
						uncovered.node = next
						return 0, retained_uncovered_node(uncovered, report)
					}
					frame.value = next
					frame.part_variadic = part.variadic
					frame.part_c_vararg = part.c_vararg
					frame.part_any_int = part.any_int
					frame.inferred_default = {}
					if part.type_node == 0 {
						inferred, infer_error := retained_proc_inferred_default(input, part, report, frame.in_results)
						if infer_error != .None {return 0, infer_error}
						frame.inferred_default = inferred
						result = inferred.type
					} else {
						current = part.type_node
						result = 0
					}
					continue
				}
				if using_error := retained_proc_using_validate(input, frame.node, frame.members, frame.results, report); using_error != .None {
					return 0, using_error
				}
				if frame.optional == .Boolean {
					invalid, optional_error := retained_proc_optional_boolean(input, frame.node, frame.results, report)
					if optional_error != .None {return 0, optional_error}
					if invalid {frame.optional = .None; frame.invalid_procedure = true}
				} else if frame.optional == .Allocator_Error {
					invalid, optional_error := retained_proc_optional_allocator(input, frame.node, frame.result_list, frame.results, frame.allocator_error_type, report)
					if optional_error != .None {return 0, optional_error}
					if invalid {frame.optional = .None; frame.allocator_error_type = 0; frame.invalid_procedure = true}
				}
				result, error = retained_proc_type(data.artifact, frame.members, frame.results, frame.convention, frame.variadic_index, frame.c_vararg, frame.diverging, frame.optional, frame.allocator_error_type)
				if error == .None && frame.invalid_procedure {
					(^Artifact_Data)(data.artifact).types[int(result) - 1].retained_proc_invalid = true
				}
				if error == .Invalid_Value || frame.optional != .None &&
				   (error == .Invalid_Type || error == .Invalid_Kind || error == .Uncovered_Construct ||
				    error == .Dangling_Reference) {
					uncovered := input
					uncovered.node = frame.node
					return 0, retained_uncovered_node(uncovered, report)
				}
				input.scope = frame.enclosing_scope
				input.context_availability = frame.enclosing_context
				input.signature_scope = frame.enclosing_signature_scope
			case .Struct_Type:
				field_error := retained_struct_add_field(input, frame.value, frame.members, result, report)
				if field_error != .None {return 0, field_error}
				next, next_error := syntax.next_sibling(input.tree, frame.value)
				if next_error != .None {return 0, .Invalid_Value}
				if next != 0 {
					type_node, type_error := retained_struct_field_type(input, next, report)
					if type_error != .None {return 0, type_error}
					frame.value = next
					current = type_node
					result = 0
					continue
				}
				result, error = retained_struct_finish(input, frame.node, frame.members, frame.struct_tags, report)
				if error == .None && frame.invalid_aggregate {
					(^Artifact_Data)(data.artifact).types[int(result) - 1].retained_aggregate_invalid = true
				}
			case .Map_Type:
				covered, key_error := retained_map_key_covered(data.artifact, frame.key, input.description)
				if key_error != .None {return 0, key_error}
				if !covered {
					uncovered := input
					uncovered.node = frame.node
					result, error = retained_map_invalid_key(uncovered, frame.key, result, report)
				} else {
					result, error = artifact_map(data.artifact, frame.key, result)
				}
			case: return 0, .Invalid_Value
			}
			if error != .None {return 0, error}
			resize(&frames, len(frames) - 1)
			continue
		}
		node, node_error := syntax.node(input.tree, current)
		if node_error != .None {return 0, .Invalid_Value}
		#partial switch node.kind {
		case .Polymorphic_Type:
			bound := input
			bound.node = current
			if len(input.polymorphic_bindings) == 0 {return 0, retained_uncovered_node(bound, report)}
			name, name_span, name_error := retained_generic_syntax_name(bound, current, true)
			if name_error == .Uncovered_Construct {return 0, retained_uncovered_node(bound, report)}
			if name_error != .None {return 0, name_error}
			symbol, lookup_error := retained_lookup_checked(bound, name, report)
			if lookup_error == .Unresolved {return 0, retained_uncovered_node(bound, report)}
			if lookup_error != .None {return 0, lookup_error}
			operand, operand_error := retained_generic_parameter_operand(data, symbol)
			if operand_error == .Unresolved {return 0, retained_uncovered_node(bound, report)}
			if operand_error != .None {return 0, operand_error}
			if operand.mode != .Type || operand.type == 0 {return 0, retained_uncovered_node(bound, report)}
			span, span_error := symbol_span(data.artifact, symbol)
			if span_error != .None {return 0, span_error}
			if span != name_span {return 0, retained_uncovered_node(bound, report)}
			matches, specialization_error := retained_type_specialized(bound, current, operand.type, report)
			if specialization_error != .None {return 0, specialization_error}
			if !matches {return 0, retained_uncovered_node(bound, report)}
			result = operand.type
		case .Call_Expression, .Selector_Expression:
			expression_input := input
			expression_input.node, expression_input.expected_type = current, 0
			value, expression_error := check_retained_expression(expression_input, report)
			if expression_error != .None {return 0, expression_error}
			if value.mode != .Type || value.type == 0 {
				return 0, retained_uncovered_node(expression_input, report)
			}
			result = value.type
		case .Identifier_Expression:
			if node.span.end < node.span.start || node.span.end > u64(len(view.text)) {
				return 0, .Invalid_Value
			}
			name := view.text[int(node.span.start):int(node.span.end)]
			guard_input := input
			guard_input.node = current
			symbol, lookup_error := retained_lookup_checked(guard_input, name, report)
			if lookup_error != .None && lookup_error != .Unresolved {return 0, lookup_error}
			if lookup_error == .None {
				kind, kind_error := symbol_kind(data.artifact, symbol)
				if kind_error != .None {return 0, kind_error}
				if kind == .Variable && len(input.polymorphic_bindings) != 0 {
					bound_artifact, bound_artifact_error := artifact_data(data.artifact)
					if bound_artifact_error != .None {return 0, bound_artifact_error}
					scope := bound_artifact.symbols[int(symbol) - 1].scope
					if scope == 0 || u64(scope) > u64(len(bound_artifact.scopes)) {return 0, .Invalid_Scope}
					parent := bound_artifact.scopes[int(scope) - 1].parent
					if parent != 0 {
						bound, bound_error := retained_generic_value_parameter(input, parent, symbol)
						if bound_error != .None {return 0, bound_error}
						if bound {
							generic := scope_member(bound_artifact, parent, name, false)
							value, value_error := retained_generic_parameter_operand(data, generic)
							if value_error != .None {return 0, value_error}
							if value.mode == .Type {
								result, symbol = value.type, generic
							}
						}
					}
				}
				if kind == .Type_Name {
					type_error: Error
					result, type_error = symbol_type(data.artifact, symbol)
					if type_error != .None {return 0, type_error}
				} else if kind == .Constant {
					for entry, entry_index in data.declarations {
						if entry.collected.symbol != symbol {continue}
						if symbol == input.retention_owner && entry.state == .Resolving && entry.named_type_owner != 0 {
							inline := true
							supported_inline := true
							for frame in frames {
								if frame.kind == .Pointer_Type || frame.kind == .Multi_Pointer_Type ||
								   frame.kind == .Slice_Type || frame.kind == .Dynamic_Array_Type ||
								   frame.kind == .Procedure_Type ||
								   frame.kind == .Map_Type && frame.key != 0 {
									result = entry.named_type_owner
									break
								}
								#partial switch frame.kind {
								case .Map_Type:
									inline = false
								case .Struct_Type, .Union_Type, .Array_Type:
								case: supported_inline = false
								}
							}
							if result == 0 && inline && supported_inline && len(frames) != 0 {
								if input.diagnostics == nil {return 0, retained_uncovered_node(guard_input, report)}
								if append(&cycles, current) != 1 {return 0, .Allocation_Failed}
								cycle_error := retained_type_cycle_found(guard_input, entry_index, current, node.span, report)
								if cycle_error != .None {return 0, cycle_error}
								if recovery_type == 0 {
									recovery_type, cycle_error = append_type((^Artifact_Data)(data.artifact), Type_Info{kind = .Invalid})
									if cycle_error != .None {return 0, cycle_error}
								}
								result = recovery_type
							}
						} else if entry.state == .Resolving && entry.named_type_owner != 0 {
							indirect, known, path_error := retained_type_path_reentry(data, entry_index, frames[:])
							if path_error != .None {return 0, path_error}
							if known {
								if data.active_declaration <= 0 || data.active_declaration > len(data.declarations) {
									return 0, .Invalid_Value
								}
								if !indirect {
									if cycle_error := retained_type_cycle_found(guard_input, entry_index, current, node.span, report); cycle_error != .None {
										return 0, cycle_error
									}
									if recovery_type == 0 {
										recovery_error: Error
										recovery_type, recovery_error = append_type((^Artifact_Data)(data.artifact), Type_Info{kind = .Invalid})
										if recovery_error != .None {return 0, recovery_error}
									}
									result = recovery_type
								} else {
									result = entry.named_type_owner
								}
								data.declarations[data.active_declaration - 1].incomplete_type_dependency = true
							}
						} else if entry.state == .Resolving && entry.named_type_owner == 0 {
							indirect, known, path_error := retained_type_path_reentry(data, entry_index, frames[:])
							if path_error != .None {return 0, path_error}
							if known && indirect && !entry.typed {
								provisional, provisional_error := retained_provisional_type_alias(input, entry_index)
								if provisional_error != .None {return 0, provisional_error}
								result = provisional
							}
						} else if entry.state == .Unresolved || entry.state == .Constructed {
							indirect, known := retained_type_path_indirection(frames[:])
							start := len(data.type_path_frames)
							if len(frames) > max(int) - start {return 0, .Too_Large}
							if len(frames) != 0 && data.type_path_frames == nil {
								items, allocation_error := make([dynamic]Retained_Type_Path_Frame, 0, len(frames), data.allocator)
								if allocation_error != nil {return 0, .Allocation_Failed}
								data.type_path_frames = items
							}
							if reserve(&data.type_path_frames, start + len(frames)) != nil {return 0, .Allocation_Failed}
							for frame in frames {
								append(&data.type_path_frames, Retained_Type_Path_Frame{frame.kind, frame.key, frame.count})
							}
							data.declarations[entry_index].type_parent_indirect = indirect
							data.declarations[entry_index].type_parent_known = known
							data.declarations[entry_index].type_parent_frame_start = start
							data.declarations[entry_index].type_parent_frame_count = len(frames)
							resolved, resolve_error := retained_resolve_declaration_internal(guard_input, symbol, report, true)
							data.declarations[entry_index].type_parent_indirect = false
							data.declarations[entry_index].type_parent_known = false
							data.declarations[entry_index].type_parent_frame_start = 0
							data.declarations[entry_index].type_parent_frame_count = 0
							resize(&data.type_path_frames, start)
							if resolve_error != .None {return 0, resolve_error}
							if resolved.mode == .Type {
								result = resolved.type
								if data.declarations[entry_index].state == .Constructed {
									if data.active_declaration <= 0 || data.active_declaration > len(data.declarations) {
										return 0, .Invalid_Value
									}
									data.declarations[data.active_declaration - 1].incomplete_type_dependency = true
								}
							} else if resolved.mode == .Invalid && retained_type_cycle_includes(data, entry_index) {
								if recovery_type == 0 {
									recovery_type, resolve_error = append_type((^Artifact_Data)(data.artifact), Type_Info{kind = .Invalid})
									if resolve_error != .None {return 0, resolve_error}
								}
								result = recovery_type
							}
						} else if entry.state == .Failed && retained_type_cycle_includes(data, entry_index) {
							if replay_error := retained_type_cycle_replay(guard_input, entry_index, report); replay_error != .None {
								return 0, replay_error
							}
							if recovery_type == 0 {
								recovery_error: Error
								recovery_type, recovery_error = append_type((^Artifact_Data)(data.artifact), Type_Info{kind = .Invalid})
								if recovery_error != .None {return 0, recovery_error}
							}
							result = recovery_type
						}
						break
					}
				}
			}
			if result == 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			if input.retention_owner != 0 {
				_, universe_error := retained_universe_operand(input.checker, symbol)
				if universe_error != .None && universe_error != .Unresolved {return 0, universe_error}
				if universe_error == .Unresolved && !retained_generic_is_parameter(data, symbol) {
					if dependency_error := retained_reference_dependency(input, symbol, node.span); dependency_error != .None {
						return 0, dependency_error
					}
				}
			}
		case .Type_Region, .Parenthesized_Expression:
			child, child_error := syntax.first_child(input.tree, current)
			if child_error != .None || child == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, child)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			current = child
		case .Helper_Type:
			hash, hash_error := syntax.first_child(input.tree, current)
			if hash_error != .None || hash == 0 {return 0, .Invalid_Value}
			hash_node, hash_node_error := syntax.node(input.tree, hash)
			name, name_error := syntax.next_sibling(input.tree, hash)
			if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {return 0, .Invalid_Value}
			name_node, name_node_error := syntax.node(input.tree, name)
			child, child_error := syntax.next_sibling(input.tree, name)
			if name_node_error != .None || name_node.kind != .Name || child_error != .None || child == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, child)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			current = child
		case .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Dynamic_Array_Type:
			first, first_error := syntax.first_child(input.tree, current)
			if first_error != .None || first == 0 {return 0, .Invalid_Value}
			prefix, prefix_error := syntax.node(input.tree, first)
			if prefix_error != .None {return 0, .Invalid_Value}
			if node.kind == .Pointer_Type && prefix.kind != .Operator ||
			   node.kind != .Pointer_Type && prefix.kind != .Type_Parameters {
				return 0, .Invalid_Value
			}
			if node.kind != .Pointer_Type {
				marker, marker_error := syntax.first_child(input.tree, first)
				if marker_error != .None {return 0, .Invalid_Value}
				if node.kind == .Slice_Type && marker != 0 || node.kind != .Slice_Type && marker == 0 {
					return 0, .Invalid_Value
				}
				if marker != 0 {
					marker_node, marker_node_error := syntax.node(input.tree, marker)
					next, next_error := syntax.next_sibling(input.tree, marker)
					if marker_node_error != .None || next_error != .None || marker_node.kind != .Operator || next != 0 {
						return 0, .Invalid_Value
					}
				}
			}
			element, element_error := syntax.next_sibling(input.tree, first)
			if element_error != .None || element == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, element)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = node.kind})
			current = element
		case .Type_Directive:
			hash, hash_error := syntax.first_child(input.tree, current)
			if hash_error != .None || hash == 0 {return 0, .Invalid_Value}
			hash_node, hash_node_error := syntax.node(input.tree, hash)
			name, name_error := syntax.next_sibling(input.tree, hash)
			if hash_node_error != .None || hash_node.kind != .Operator || name_error != .None || name == 0 {
				return 0, .Invalid_Value
			}
			name_node, name_node_error := syntax.node(input.tree, name)
			value, value_error := syntax.next_sibling(input.tree, name)
			if name_node_error != .None || name_node.kind != .Name || value_error != .None || value == 0 ||
			   name_node.span.end < name_node.span.start || name_node.span.end > u64(len(view.text)) {
				return 0, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, value)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			spelling := view.text[int(name_node.span.start):int(name_node.span.end)]
			if spelling != "row_major" && spelling != "column_major" && spelling != "simd" && spelling != "soa" && spelling != "sparse" {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{
				kind = .Type_Directive, node = current, value = value,
				row_major = spelling == "row_major", simd = spelling == "simd", soa = spelling == "soa",
				sparse = spelling == "sparse",
			})
			current = value
		case .Matrix_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			parameters, parameters_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || parameters_error != .None || parameters == 0 {
				return 0, .Invalid_Value
			}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			element, element_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
			   element_error != .None || element == 0 {return 0, .Invalid_Value}
			next, next_error := syntax.next_sibling(input.tree, element)
			if next_error != .None || next != 0 {return 0, .Invalid_Value}
			matrix_input := input
			matrix_input.node = current
			rows, columns, dimension_error := retained_matrix_dimensions(matrix_input, parameters, report)
			if dimension_error != .None {return 0, dimension_error}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Matrix_Type, node = current, count = rows, columns = columns})
			current = element
		case .Fixed_Dynamic_Array_Type:
			parameters, parameters_error := syntax.first_child(input.tree, current)
			if parameters_error != .None || parameters == 0 {return 0, .Invalid_Value}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			element, element_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
			   element_error != .None || element == 0 {return 0, .Invalid_Value}
			after_element, after_element_error := syntax.next_sibling(input.tree, element)
			marker, marker_error := syntax.first_child(input.tree, parameters)
			if after_element_error != .None || after_element != 0 || marker_error != .None || marker == 0 {
				return 0, .Invalid_Value
			}
			marker_node, marker_node_error := syntax.node(input.tree, marker)
			separator, separator_error := syntax.next_sibling(input.tree, marker)
			if marker_node_error != .None || marker_node.kind != .Operator || separator_error != .None || separator == 0 {
				return 0, .Invalid_Value
			}
			separator_node, separator_node_error := syntax.node(input.tree, separator)
			count_node, count_node_error := syntax.next_sibling(input.tree, separator)
			if separator_node_error != .None || separator_node.kind != .Operator || count_node_error != .None {
				return 0, .Invalid_Value
			}
			if count_node == 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			after_count, after_count_error := syntax.next_sibling(input.tree, count_node)
			if after_count_error != .None || after_count != 0 {return 0, .Invalid_Value}
			count_input := input
			count_input.node = count_node
			count_input.expected_type = 0
			operand, operand_error := check_retained_expression(count_input, report)
			if operand_error != .None {return 0, operand_error}
			count, covered, value_error := retained_array_count(input, operand)
			if value_error != .None {return 0, value_error}
			if !covered || !retained_array_count_proven(count) {
				return 0, retained_uncovered_node(count_input, report)
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Fixed_Dynamic_Array_Type, count = count})
			current = element
		case .Array_Type:
			parameters, parameters_error := syntax.first_child(input.tree, current)
			if parameters_error != .None || parameters == 0 {return 0, .Invalid_Value}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			element, element_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters ||
			   element_error != .None || element == 0 {
				return 0, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, element)
			count_node, count_error := syntax.first_child(input.tree, parameters)
			if next_error != .None || next != 0 || count_error != .None || count_node == 0 {
				return 0, .Invalid_Value
			}
			count_next, count_next_error := syntax.next_sibling(input.tree, count_node)
			if count_next_error != .None || count_next != 0 {return 0, .Invalid_Value}
			count_input := input
			count_input.node = count_node
			count_input.expected_type = 0
			if current == inferred_array {
				marker, marker_error := syntax.node(input.tree, count_node)
				if marker_error != .None || marker.kind != .Operator ||
				   marker.tokens.end != marker.tokens.start + 1 {return 0, .Invalid_Value}
				token, token_error := syntax.token(input.tree, marker.tokens.start)
				if token_error != .None || token.kind != .Question || token.span != marker.span {
					return 0, .Invalid_Value
				}
				if !retained_array_count_proven(inferred_count) {
					return 0, retained_uncovered_node(count_input, report)
				}
				if len(frames) == max(int) {return 0, .Too_Large}
				if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
				append(&frames, Retained_Type_Frame{kind = .Array_Type, count = inferred_count})
				current = element
				continue
			}
			operand, operand_error := check_retained_expression(count_input, report)
			if operand_error != .None {return 0, operand_error}
			if operand.mode == .Type {
				if len(frames) == max(int) {return 0, .Too_Large}
				if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
				sparse := len(frames) != 0 && frames[len(frames) - 1].kind == .Type_Directive &&
				          frames[len(frames) - 1].sparse
				append(&frames, Retained_Type_Frame{kind = .Array_Type, node = current, key = operand.type, sparse = sparse})
				current = element
				continue
			}
			count, covered, value_error := retained_array_count(input, operand)
			if value_error != .None {return 0, value_error}
			if !covered || !retained_array_count_proven(count) {
				return 0, retained_uncovered_node(count_input, report)
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Array_Type, count = count})
			current = element
		case .Bit_Field_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			backing, backing_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || backing_error != .None || backing == 0 {
				return 0, .Invalid_Value
			}
			fields, fields_error := syntax.next_sibling(input.tree, backing)
			if fields_error != .None {return 0, .Invalid_Value}
			if fields == 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			after, after_error := syntax.next_sibling(input.tree, fields)
			if fields_node_error != .None || after_error != .None {return 0, .Invalid_Value}
			if fields_node.kind != .Field_List || after != 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Bit_Field_Type, node = current, value = fields})
			current = backing
		case .Enum_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			next, next_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || next_error != .None || next == 0 {
				return 0, .Invalid_Value
			}
			next_node, next_node_error := syntax.node(input.tree, next)
			if next_node_error != .None {return 0, .Invalid_Value}
			if next_node.kind == .Field_List {
				after, after_error := syntax.next_sibling(input.tree, next)
				if after_error != .None || after != 0 {return 0, .Invalid_Value}
				base, base_error := retained_typed_basic(data.artifact, .Int)
				if base_error != .None {return 0, base_error}
				enum_input := input
				enum_input.node = current
				result, base_error = retained_enum_fields(enum_input, next, base, report)
				if base_error != .None {return 0, base_error}
				continue
			}
			fields, fields_error := syntax.next_sibling(input.tree, next)
			if fields_error != .None || fields == 0 {return 0, .Invalid_Value}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			after, after_error := syntax.next_sibling(input.tree, fields)
			if fields_node_error != .None || after_error != .None {return 0, .Invalid_Value}
			if fields_node.kind != .Field_List || after != 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Enum_Type, node = current, value = fields})
			current = next
		case .Bit_Set_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			parameters, parameters_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || parameters_error != .None || parameters == 0 {
				return 0, .Invalid_Value
			}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			after, after_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters || after_error != .None || after != 0 {
				return 0, .Invalid_Value
			}
			element, element_error := syntax.first_child(input.tree, parameters)
			if element_error != .None || element == 0 {return 0, .Invalid_Value}
			inner_element, element_node, element_node_error := retained_builtin_unparen(input.tree, element)
			if element_node_error != .None {return 0, element_node_error}
			separator, separator_error := syntax.next_sibling(input.tree, element)
			if separator_error != .None {return 0, .Invalid_Value}
			backing := syntax.Node_ID(0)
			if separator != 0 {
				separator_node, separator_node_error := syntax.node(input.tree, separator)
				backing, separator_error = syntax.next_sibling(input.tree, separator)
				if separator_node_error != .None || separator_node.kind != .Operator || separator_error != .None || backing == 0 {
					return 0, .Invalid_Value
				}
				after_backing, after_backing_error := syntax.next_sibling(input.tree, backing)
				if after_backing_error != .None || after_backing != 0 {return 0, .Invalid_Value}
			}
			if element_node.kind == .Range_Expression {
				range_input := input
				range_input.node = inner_element
				range_type, lower, upper, range_error := retained_bit_set_range(range_input, report, element)
				if range_error != .None {return 0, range_error}
				if range_type == 0 {
					result, range_error = append_type((^Artifact_Data)(data.artifact), Type_Info{kind = .Bit_Set, retained_bit_set = true})
					if range_error != .None {return 0, range_error}
					continue
				}
				if backing == 0 {
					result, range_error = retained_range_bit_set(data.artifact, range_type, 0, lower, upper, input.description)
					if range_error == .Too_Small {
						range_input.node = element
						result, range_error = retained_bit_set_negative_capacity(range_input, element, lower, upper, report)
					}
					if range_error == .Invalid_Type || range_error == .Invalid_Kind || range_error == .Invalid_Value ||
					   range_error == .Overflow || range_error == .Too_Small {
						return 0, retained_uncovered_node(range_input, report)
					}
					if range_error != .None {return 0, range_error}
					continue
				}
				if len(frames) == max(int) {return 0, .Too_Large}
				if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
				append(&frames, Retained_Type_Frame{
					kind = .Bit_Set_Type, node = current, key = range_type, value = backing,
					bit_set_interval = element, range = true, lower = lower, upper = upper,
				})
				current = backing
				continue
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Bit_Set_Type, node = current, value = backing, bit_set_interval = element})
			current = element
		case .Map_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			parameters, parameters_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || parameters_error != .None || parameters == 0 {
				return 0, .Invalid_Value
			}
			parameters_node, parameters_node_error := syntax.node(input.tree, parameters)
			value, value_error := syntax.next_sibling(input.tree, parameters)
			if parameters_node_error != .None || parameters_node.kind != .Type_Parameters || value_error != .None || value == 0 {
				return 0, .Invalid_Value
			}
			next, next_error := syntax.next_sibling(input.tree, value)
			key, key_error := syntax.first_child(input.tree, parameters)
			if next_error != .None || next != 0 || key_error != .None {return 0, .Invalid_Value}
			if key == 0 {
				uncovered := input
				uncovered.node = current
				return 0, retained_uncovered_node(uncovered, report)
			}
			key_next, key_next_error := syntax.next_sibling(input.tree, key)
			if key_next_error != .None || key_next != 0 {return 0, .Invalid_Value}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Map_Type, node = current, value = value})
			current = key
		case .Procedure_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			part, part_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || part_error != .None || part == 0 {
				return 0, .Invalid_Value
			}
			part_node, part_node_error := syntax.node(input.tree, part)
			if part_node_error != .None {return 0, .Invalid_Value}
			convention := ""
			invalid_convention := false
			if part_node.kind == .Calling_Convention {
				written_convention, convention_error := retained_proc_written_convention(input, part, report)
				if convention_error == .Invalid_Kind {
					invalid_convention = true
					convention_error = .None
				}
				if convention_error != .None {return 0, convention_error}
				convention = written_convention
				part, part_error = syntax.next_sibling(input.tree, part)
				if part_error != .None || part == 0 {return 0, .Invalid_Value}
				part_node, part_node_error = syntax.node(input.tree, part)
				if part_node_error != .None {return 0, .Invalid_Value}
			} else if input.foreign_syntax {
				convention = "cdecl"
				if current == input.foreign_proc_declaration && len(input.foreign_default_convention) != 0 {
					default_convention, convention_error := retained_proc_convention(input.foreign_default_convention, input.description)
					if convention_error == .Invalid_Kind && default_convention != "" {
						invalid_convention = true
						convention_error = .None
					}
					if convention_error == .Invalid_Value || convention_error == .Invalid_Kind {
						uncovered := input
						uncovered.node = current
						return 0, retained_uncovered_node(uncovered, report)
					}
					if convention_error != .None {return 0, convention_error}
					convention = default_convention
				}
			}
			if part_node.kind != .Parameter_List {return 0, .Invalid_Value}
			after, after_error := syntax.next_sibling(input.tree, part)
			if after_error != .None {return 0, .Invalid_Value}
			result_list := syntax.Node_ID(0)
			optional := Retained_Proc_Optional.None
			allocator_error_type := Type_ID(0)
			if after != 0 {
				arrow, arrow_error := syntax.node(input.tree, after)
				if arrow_error != .None {return 0, .Invalid_Value}
				if arrow.kind == .Operator {
					result_list, after_error = syntax.next_sibling(input.tree, after)
					if after_error != .None || result_list == 0 {return 0, .Invalid_Value}
					result_node, result_error := syntax.node(input.tree, result_list)
					if result_error != .None || result_node.kind != .Result_List {return 0, .Invalid_Value}
					after, after_error = syntax.next_sibling(input.tree, result_list)
					if after_error != .None {return 0, .Invalid_Value}
				}
				if after != 0 && current == input.node && len(input.polymorphic_bindings) > 0 &&
				   input.lexical_body == nil && input.enclosing_procedure == 0 {
					clause, clause_error := syntax.node(input.tree, after)
					if clause_error != .None {return 0, .Invalid_Value}
					if clause.kind == .Where_Clause {
						after, after_error = syntax.next_sibling(input.tree, after)
						if after_error != .None {return 0, .Invalid_Value}
					}
				}
				if after != 0 {
					tag_error: Error
					optional, _, tag_error = retained_proc_optional_tag(input, after, report)
					if tag_error != .None {return 0, tag_error}
					next, next_error := syntax.next_sibling(input.tree, after)
					if next_error != .None {return 0, .Invalid_Value}
					if next != 0 {
						uncovered := input
						uncovered.node = next
						return 0, retained_uncovered_node(uncovered, report)
					}
				}
			}
			diverging := false
			if result_list != 0 {
				marker, marker_error := syntax.first_child(input.tree, result_list)
				if marker_error != .None {return 0, .Invalid_Value}
				if marker != 0 {
					marker_node, marker_node_error := syntax.node(input.tree, marker)
					if marker_node_error != .None {return 0, .Invalid_Value}
					if marker_node.kind == .Operator {
						token, token_error := syntax.token(input.tree, marker_node.tokens.start)
						after_marker, after_marker_error := syntax.next_sibling(input.tree, marker)
						if token_error != .None || after_marker_error != .None {return 0, .Invalid_Value}
						if token.kind == .Not && marker_node.tokens.end == marker_node.tokens.start + 1 &&
						   after_marker == 0 {
							diverging = true
							result_list = 0
						}
					}
				}
			}
			if invalid_convention {
				convention_error := retained_proc_target_convention_diagnostic(input, current, part, result_list, convention, report)
				if convention_error != .None {return 0, convention_error}
			}
			invalid_optional, optional_error := retained_proc_optional_count(input, current, part, result_list, optional, report, invalid_convention)
			if optional_error != .None {return 0, optional_error}
			if invalid_optional {optional = .None}
			if optional == .Both {
				if !invalid_convention {
					conflict_error := retained_proc_optional_conflict(input, current, result_list, report)
					if conflict_error != .None {return 0, conflict_error}
				}
				invalid_optional = true
				optional = .Boolean
			}
			if optional == .Allocator_Error {
				allocator_error: Error
				allocator_error_type, allocator_error = retained_runtime_type(input, .Allocator_Error)
				if allocator_error != .None {
					uncovered := input
					uncovered.node = after
					return 0, retained_uncovered_node(uncovered, report)
				}
			}
			params, params_error := artifact_scope(data.artifact, input.scope, .Block)
			if params_error != .None {return 0, params_error}
			results, results_error := artifact_scope(data.artifact, params, .Block)
			if results_error != .None {return 0, results_error}
			first, first_error := syntax.first_child(input.tree, part)
			if first_error != .None {return 0, .Invalid_Value}
			in_results := false
			if first == 0 && result_list != 0 {
				first, first_error = syntax.first_child(input.tree, result_list)
				if first_error != .None {return 0, .Invalid_Value}
				in_results = true
			}
			if first == 0 {
				result, params_error = retained_proc_type(data.artifact, params, results, convention, diverging = diverging, optional = optional, allocator_error_type = allocator_error_type)
				if params_error == .None && (invalid_optional || invalid_convention) {(^Artifact_Data)(data.artifact).types[int(result) - 1].retained_proc_invalid = true}
				if optional != .None &&
				   (params_error == .Invalid_Value || params_error == .Invalid_Type ||
				    params_error == .Invalid_Kind || params_error == .Uncovered_Construct ||
				    params_error == .Dangling_Reference) {
					uncovered := input
					uncovered.node = current
					return 0, retained_uncovered_node(uncovered, report)
				}
				if params_error != .None {return 0, params_error}
				continue
			}
			signature_part, type_error := retained_proc_part_type(input, first, in_results, report)
			if type_error != .None {return 0, type_error}
			if signature_part.no_broadcast {
				uncovered := input
				uncovered.node = first
				return 0, retained_uncovered_node(uncovered, report)
			}
			invalid_names := invalid_optional || invalid_convention
			if in_results {
				before := 0
				if input.diagnostics != nil {before = input.diagnostics.message_count}
				name_error := retained_proc_result_name_diagnostics(input, first, report)
				if name_error != .None {return 0, name_error}
				invalid_names = invalid_names || input.diagnostics != nil && input.diagnostics.message_count != before
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Procedure_Type, node = current, value = first, members = params, results = results, result_list = result_list, invalid_procedure = invalid_names, in_results = in_results, enclosing_scope = input.scope, enclosing_context = input.context_availability, enclosing_signature_scope = input.signature_scope, convention = convention, part_variadic = signature_part.variadic, part_c_vararg = signature_part.c_vararg, part_any_int = signature_part.any_int, variadic_index = -1, diverging = diverging, optional = optional, allocator_error_type = allocator_error_type})
			input.scope = results if in_results else params
			input.context_availability = .Available if convention == "" else .Unavailable
			input.signature_scope = params
			if signature_part.type_node == 0 {
				inferred, infer_error := retained_proc_inferred_default(input, signature_part, report, in_results)
				if infer_error != .None {return 0, infer_error}
				frames[len(frames) - 1].inferred_default = inferred
				result = inferred.type
			} else {
				current = signature_part.type_node
			}
		case .Union_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			fields, fields_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || fields_error != .None || fields == 0 {
				return 0, .Invalid_Value
			}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			if fields_node_error != .None {return 0, .Invalid_Value}
			nil_policy := Nil_Policy.Tagged
			alignment: u64
			align_argument: syntax.Node_ID
			invalid_aggregate := false
			tags: syntax.Node_ID
			if fields_node.kind == .Aggregate_Tag_List {
				tags = fields
				fields, fields_error = syntax.next_sibling(input.tree, fields)
				if fields_error != .None || fields == 0 {return 0, .Invalid_Value}
				fields_node, fields_node_error = syntax.node(input.tree, fields)
				if fields_node_error != .None {return 0, .Invalid_Value}
			}
			if fields_node.kind != .Field_List {
				uncovered := input
				uncovered.node = fields
				return 0, retained_uncovered_node(uncovered, report)
			}
			next, next_error := syntax.next_sibling(input.tree, fields)
			variant, variant_error := syntax.first_child(input.tree, fields)
			if next_error != .None || next != 0 || variant_error != .None {return 0, .Invalid_Value}
			early_nil, early_error := retained_union_early_no_nil(input, tags, variant)
			if early_error != .None {return 0, early_error}
			if early_nil {
				diagnostic_error := retained_union_no_nil_diagnostic(input, current, operator, variant == 0, report)
				if diagnostic_error != .None {return 0, diagnostic_error}
			}
			if tags != 0 {
				before := 0
				if input.diagnostics != nil {before = input.diagnostics.message_count}
				policy, align, argument, tag_error := retained_union_tags(input, tags, report)
				if tag_error != .None {return 0, tag_error}
				if input.diagnostics != nil {invalid_aggregate = input.diagnostics.message_count != before}
				nil_policy, alignment, align_argument = policy, align, argument
			}
			members, scope_error := artifact_scope(data.artifact, input.scope, .Block)
			if scope_error != .None {return 0, scope_error}
			if variant == 0 {
				invalid_nil := nil_policy == .No_Nil
				if invalid_nil && !early_nil {
					diagnostic_error := retained_union_no_nil_diagnostic(input, current, operator, true, report)
					if diagnostic_error != .None {return 0, diagnostic_error}
				}
				if alignment != 0 {
					diagnostic_error := retained_union_empty_alignment_diagnostic(input, align_argument, report)
					if diagnostic_error != .None {return 0, diagnostic_error}
					alignment = 0
					invalid_aggregate = true
				}
				result, scope_error = retained_union_type(data.artifact, members, nil_policy, alignment, input.description, invalid_nil)
				if scope_error == .Invalid_Value || scope_error == .Invalid_Kind || scope_error == .Invalid_Type {
					uncovered := input
					uncovered.node = current
					return 0, retained_uncovered_node(uncovered, report)
				}
				if scope_error != .None {return 0, scope_error}
				if invalid_aggregate {(^Artifact_Data)(data.artifact).types[int(result) - 1].retained_aggregate_invalid = true}
				continue
			}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Union_Type, node = current, value = variant, members = members, nil_policy = nil_policy, alignment = alignment, invalid_aggregate = invalid_aggregate, invalid_union_nil = early_nil})
			current = variant
		case .Struct_Type:
			operator, operator_error := syntax.first_child(input.tree, current)
			if operator_error != .None || operator == 0 {return 0, .Invalid_Value}
			operator_node, operator_node_error := syntax.node(input.tree, operator)
			fields, fields_error := syntax.next_sibling(input.tree, operator)
			if operator_node_error != .None || operator_node.kind != .Operator || fields_error != .None || fields == 0 {
				return 0, .Invalid_Value
			}
			fields_node, fields_node_error := syntax.node(input.tree, fields)
			if fields_node_error != .None {return 0, .Invalid_Value}
			struct_tags: Retained_Struct_Tags
			invalid_aggregate := false
			if fields_node.kind == .Aggregate_Tag_List {
				before := 0
				if input.diagnostics != nil {before = input.diagnostics.message_count}
				parsed_tags, tag_error := retained_struct_tags(input, fields, report)
				if tag_error != .None {return 0, tag_error}
				if input.diagnostics != nil {invalid_aggregate = input.diagnostics.message_count != before}
				struct_tags = parsed_tags
				fields, fields_error = syntax.next_sibling(input.tree, fields)
				if fields_error != .None || fields == 0 {return 0, .Invalid_Value}
				fields_node, fields_node_error = syntax.node(input.tree, fields)
				if fields_node_error != .None {return 0, .Invalid_Value}
			}
			if fields_node.kind != .Field_List {
				uncovered := input
				uncovered.node = fields
				return 0, retained_uncovered_node(uncovered, report)
			}
			next, next_error := syntax.next_sibling(input.tree, fields)
			field, field_error := syntax.first_child(input.tree, fields)
			if next_error != .None || next != 0 || field_error != .None {return 0, .Invalid_Value}
			members, scope_error := artifact_scope(data.artifact, input.scope, .Block)
			if scope_error != .None {return 0, scope_error}
			if field == 0 {
				result, scope_error = retained_struct_finish(input, current, members, struct_tags, report)
				if scope_error != .None {return 0, scope_error}
				if invalid_aggregate {(^Artifact_Data)(data.artifact).types[int(result) - 1].retained_aggregate_invalid = true}
				continue
			}
			type_node, type_error := retained_struct_field_type(input, field, report)
			if type_error != .None {return 0, type_error}
			if len(frames) == max(int) {return 0, .Too_Large}
			if reserve(&frames, len(frames) + 1) != nil {return 0, .Allocation_Failed}
			append(&frames, Retained_Type_Frame{kind = .Struct_Type, node = current, value = field, members = members, struct_tags = struct_tags, invalid_aggregate = invalid_aggregate})
			current = type_node
		case:
			uncovered := input
			uncovered.node = current
			return 0, retained_uncovered_node(uncovered, report)
		}
	}
}

@(private="package", require_results)
retained_map_key_covered :: proc(artifact: Artifact, id: Type_ID, description: target.Description) -> (bool, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return false, error}
	current := id
	for _ in 0..=len(data.types) {
		canonical, identity_error := type_identity(artifact, current)
		if identity_error != .None {return false, identity_error}
		info := data.types[int(canonical) - 1]
		#partial switch info.kind {
		case .Basic:
			return info.basic.untyped == .Invalid && info.basic.typed != .Invalid && info.basic.typed != .Any, .None
		case .Boolean, .Integer, .Float, .String, .CString, .Raw_Pointer, .Typeid,
		     .Pointer, .Multi_Pointer, .Proc:
			return true, .None
		case .Distinct:
			if info.elem_a == 0 {return false, .None}
			current = info.elem_a
		case:
			comparable, comparable_error := retained_type_comparable(artifact, canonical)
			if comparable_error == .Uncovered_Construct {return false, .None}
			if comparable_error != .None || !comparable {return false, comparable_error}
			size, _, extent_error := retained_type_extent(artifact, canonical, description)
			if extent_error == .Invalid_Kind || extent_error == .Invalid_Type ||
			   extent_error == .Overflow || extent_error == .Dangling_Reference {
				return false, .None
			}
			if extent_error != .None {return false, extent_error}
			return size != 0, .None
		}
	}
	return false, .Invalid_Type
}
