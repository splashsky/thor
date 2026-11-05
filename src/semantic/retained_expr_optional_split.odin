package semantic

import "../syntax"

@(private="package")
retained_optional_failure_valid :: proc(artifact: Artifact, type: Type_ID) -> (bool, Error) {
	class, class_error := retained_value_class(artifact, type)
	if class_error != .None && class_error != .Invalid_Kind {return false, class_error}
	if class_error == .None && class == .Bool {return true, .None}
	nilable, nil_error := retained_nilable(artifact, type)
	if nil_error == .Invalid_Kind {return false, .None}
	return nilable, nil_error
}

@(require_results)
retained_optional_split :: proc(checker: Retained_Checker, tree: syntax.Tree, child: Retained_Operand) -> (success, failure: Type_ID, error: Error) {
	if checker == nil {return 0, 0, .Invalid_Value}
	if child.mode != .Value && child.mode != .Variable && child.mode != .Constant &&
	   child.mode != .Map_Index && child.mode != .Optional_Ok && child.mode != .Optional_Ok_Pointer {
		return 0, 0, .Uncovered_Construct
	}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, 0, artifact_error}
	if child.type == 0 || u64(child.type) > u64(len(artifact.types)) {return 0, 0, .Invalid_Type}
	if child.provenance.id == 0 {return 0, 0, .Invalid_Value}
	original, node_error := syntax.node(tree, child.provenance.id)
	if node_error != .None || original.span != child.provenance.span {return 0, 0, .Invalid_Value}
	_, node, unparen_error := retained_builtin_unparen(tree, child.provenance.id)
	if unparen_error != .None {return 0, 0, unparen_error}
	identity, identity_error := type_identity(data.artifact, child.type)
	if identity_error != .None {return 0, 0, identity_error}
	info, info_error := type_info(data.artifact, identity)
	if info_error != .None {return 0, 0, info_error}
	if child.mode == .Optional_Ok && child.optional_results != 0 && node.kind == .Call_Expression {
		count, count_error := tuple_count(data.artifact, child.optional_results)
		if count_error != .None {return 0, 0, count_error}
		if count != 2 {return 0, 0, .Invalid_Value}
		first, first_error := tuple_element(data.artifact, child.optional_results, 0)
		if first_error != .None {return 0, 0, first_error}
		same, same_error := types_equal(data.artifact, first, child.type)
		if same_error != .None {return 0, 0, same_error}
		if !same {return 0, 0, .Invalid_Value}
		last, last_error := tuple_element(data.artifact, child.optional_results, 1)
		return first, last, last_error
	}
	if info.kind == .Tuple {
		if child.mode != .Value && child.mode != .Optional_Ok {return 0, 0, .Uncovered_Construct}
		count, count_error := tuple_count(data.artifact, identity)
		if count_error != .None {return 0, 0, count_error}
		if count < 2 {return 0, 0, .Uncovered_Construct}
		last, last_error := tuple_element(data.artifact, identity, count - 1)
		if last_error != .None {return 0, 0, last_error}
		if count == 2 {
			first, first_error := tuple_element(data.artifact, identity, 0)
			if first_error != .None {return 0, 0, first_error}
			return first, last, .None
		}
		records, ok := retained_tuple_range(artifact, identity)
		if !ok {return 0, 0, .Dangling_Reference}
		elements, allocation_error := make([]Tuple_Element, count - 1, data.allocator)
		if allocation_error != nil {return 0, 0, .Allocation_Failed}
		defer delete(elements, data.allocator)
		for record, index in records[:count - 1] {
			if u64(record.name_off) + u64(record.name_len) > u64(len(artifact.pool)) {
				return 0, 0, .Dangling_Reference
			}
			name := artifact.pool[int(record.name_off):int(record.name_off + record.name_len)]
			elements[index] = {record.type, string(name)}
		}
		leading, leading_error := artifact_tuple(data.artifact, elements)
		if leading_error != .None {return 0, 0, leading_error}
		return leading, last, .None
	}
	optional := child.mode == .Map_Index && node.kind == .Index_Expression ||
	            child.mode == .Optional_Ok && node.kind == .Type_Assertion_Expression ||
	            child.mode == .Optional_Ok_Pointer && info.kind == .Pointer
	if optional {
		for candidate, index in artifact.types {
			if candidate.kind == .Basic && candidate.basic.typed == .Bool && candidate.basic.untyped == .Invalid {
				return child.type, Type_ID(index + 1), .None
			}
		}
		status, status_error := retained_typed_basic(data.artifact, .Bool)
		if status_error != .None {return 0, 0, status_error}
		return child.type, status, .None
	}
	if child.mode == .Value || child.mode == .Variable || child.mode == .Constant {
		return 0, child.type, .None
	}
	return 0, 0, .Uncovered_Construct
}
