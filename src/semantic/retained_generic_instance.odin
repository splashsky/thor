package semantic

import "core:mem"

@(private="package")
Retained_Generic_Instance_State :: enum {
	Incomplete,
	Resolving,
	Complete,
	Where_Rejected,
}

@(private="package")
Retained_Generic_Instance_Kind :: enum {
	Record,
	Procedure,
}

@(private="package")
Retained_Generic_Procedure_Instance_ID :: distinct u32

@(private="package")
Retained_Generic_Instance :: struct {
	owner: Symbol_ID,
	type: Type_ID,
	first, count: u32,
	state: Retained_Generic_Instance_State,
	kind: Retained_Generic_Instance_Kind,
}

@(private="package")
Retained_Generic_Scalar :: struct {
	kind: Exact_Kind,
	float: f64,
	text_off, text_len: u32,
}

@(private="package")
Retained_Generic_Argument :: struct {
	mode: Addressing_Mode,
	type: Type_ID,
	name_off, name_len: u32,
	kind: Exact_Kind,
	boolean, string16_null: bool,
	string_off, string_len: u32,
	components: [4]Retained_Generic_Scalar,
}

@(private="package", require_results)
retained_generic_instance_names :: proc(checker: Retained_Checker, instance: Type_ID, parameters: []Retained_Generic_Record_Parameter) -> Error {
	if checker == nil {return .Invalid_Value}
	data, data_error := artifact_writable((^Retained_Checker_Data)(checker).artifact)
	if data_error != .None {return data_error}
	for record in data.generic_instances {
		if record.kind != .Record || record.type != instance {continue}
		if u64(record.count) != u64(len(parameters)) || u64(record.first) + u64(record.count) > u64(len(data.generic_arguments)) {
			return .Invalid_Value
		}
		extra := 0
		for parameter, i in parameters {
			stored := data.generic_arguments[int(record.first) + i]
			if parameter.name == "" || u64(stored.name_off) + u64(stored.name_len) > u64(len(data.pool)) {return .Invalid_Value}
			if stored.name_len != 0 {
				if pool_text(data, stored.name_off, stored.name_len) != parameter.name {return .Invalid_Value}
				continue
			}
			if len(parameter.name) > max(int) - extra {return .Too_Large}
			extra += len(parameter.name)
		}
		if extra > max(int) - len(data.pool) || u64(len(data.pool)) + u64(extra) > u64(max(u32)) {return .Too_Large}
		if reserve(&data.pool, len(data.pool) + extra) != nil {return .Allocation_Failed}
		for parameter, i in parameters {
			stored := &data.generic_arguments[int(record.first) + i]
			if stored.name_len != 0 {continue}
			stored.name_off, stored.name_len = u32(len(data.pool)), u32(len(parameter.name))
			append(&data.pool, parameter.name)
		}
		return .None
	}
	return .Invalid_Type
}

@(private="package", require_results)
retained_generic_exact :: proc(data: ^Artifact_Data, argument: Retained_Generic_Argument) -> (Exact_Value, Error) {
	if u64(argument.string_off) + u64(argument.string_len) > u64(len(data.pool)) {
		return {}, .Dangling_Reference
	}
	value := Exact_Value{
		kind = argument.kind, boolean = argument.boolean, string16_null = argument.string16_null,
		string_value = pool_text(data, argument.string_off, argument.string_len),
	}
	for part, i in argument.components {
		if u64(part.text_off) + u64(part.text_len) > u64(len(data.pool)) {
			return {}, .Dangling_Reference
		}
		value.components[i] = {part.kind, pool_text(data, part.text_off, part.text_len), part.float}
	}
	return value, .None
}

@(private="package", require_results)
retained_generic_instance_reserve :: proc(checker: Retained_Checker, owner: Symbol_ID, arguments: []Retained_Operand, scratch: mem.Allocator) -> (instance: Type_ID, created: bool, error: Error) {
	index: int
	index, created, error = retained_generic_key_reserve(checker, owner, arguments, scratch, .Record)
	if error != .None {return 0, false, error}
	data := (^Artifact_Data)((^Retained_Checker_Data)(checker).artifact)
	return data.generic_instances[index].type, created, .None
}

@(private="package", require_results)
retained_generic_procedure_reserve :: proc(checker: Retained_Checker, owner: Symbol_ID, arguments: []Retained_Operand, scratch: mem.Allocator) -> (Retained_Generic_Procedure_Instance_ID, bool, Error) {
	index, created, error := retained_generic_key_reserve(checker, owner, arguments, scratch, .Procedure)
	if error != .None {return 0, false, error}
	return Retained_Generic_Procedure_Instance_ID(index + 1), created, .None
}

@(private="package", require_results)
retained_generic_key_reserve :: proc(checker: Retained_Checker, owner: Symbol_ID, arguments: []Retained_Operand, scratch: mem.Allocator, kind: Retained_Generic_Instance_Kind) -> (index: int, created: bool, error: Error) {
	if checker == nil {return 0, false, .Invalid_Value}
	if scratch.procedure == nil {return 0, false, .Invalid_Allocator}
	checker_data := (^Retained_Checker_Data)(checker)
	data, artifact_error := artifact_writable(checker_data.artifact)
	if artifact_error != .None {return 0, false, artifact_error}
	if owner == 0 || u64(owner) > u64(len(data.symbols)) {return 0, false, .Invalid_Symbol}
	owner_kind := data.symbols[int(owner) - 1].kind
	if kind == .Record {
		if owner_kind != .Constant && owner_kind != .Type_Name {return 0, false, .Invalid_Kind}
	} else if kind == .Procedure {
		if owner_kind != .Procedure {return 0, false, .Invalid_Kind}
	} else {return 0, false, .Invalid_Kind}
	text_size := 0
	for argument in arguments {
		if argument.type == 0 || u64(argument.type) > u64(len(data.types)) {return 0, false, .Invalid_Type}
		if kind == .Procedure {
			path: [65]Type_ID
			if !retained_type_proven(data, argument.type, &path, 0) {return 0, false, .Uncovered_Construct}
		}
		if argument.mode == .Type {
			if argument.exact != 0 {return 0, false, .Invalid_Value}
			continue
		}
		if argument.mode != .Constant || argument.exact == 0 ||
		   u64(argument.exact) > u64(len(checker_data.values)) {return 0, false, .Invalid_Value}
		value := checker_data.values[int(argument.exact) - 1].value
		#partial switch value.kind {
		case .Bool, .String, .String16, .Integer, .Rational, .Float, .Complex, .Quaternion:
		case: return 0, false, .Uncovered_Construct
		}
		equal, compare_error := exact_compare(.Equal, value, value, scratch)
		if compare_error == .Invalid_Value || !equal && compare_error == .None {
			return 0, false, .Uncovered_Construct
		}
		if compare_error != .None {return 0, false, compare_error}
		if len(value.string_value) > max(int) - text_size {return 0, false, .Too_Large}
		text_size += len(value.string_value)
		for part in value.components {
			if len(part.text) > max(int) - text_size {return 0, false, .Too_Large}
			text_size += len(part.text)
		}
	}
	for record, record_index in data.generic_instances {
		if record.kind != kind || record.owner != owner || u64(record.count) != u64(len(arguments)) {continue}
		if u64(record.first) + u64(record.count) > u64(len(data.generic_arguments)) {
			return 0, false, .Dangling_Reference
		}
		matches := true
		for argument, i in arguments {
			stored := data.generic_arguments[int(record.first) + i]
			if stored.mode != argument.mode {matches = false; break}
			same_type: bool
			type_error: Error
			if kind == .Procedure {
				same_type, type_error = retained_type_unique_tuples_equal(checker_data.artifact, stored.type, argument.type)
			} else {
				same_type, type_error = types_equal(checker_data.artifact, stored.type, argument.type)
			}
			if type_error != .None {return 0, false, type_error}
			if !same_type {matches = false; break}
			if argument.mode == .Constant {
				previous, previous_error := retained_generic_exact(data, stored)
				if previous_error != .None {return 0, false, previous_error}
				value := checker_data.values[int(argument.exact) - 1].value
				same_value, value_error := exact_compare(.Equal, previous, value, scratch)
				if value_error == .Invalid_Value {matches = false; break}
				if value_error != .None {return 0, false, value_error}
				if !same_value {matches = false; break}
			}
		}
		if matches {return record_index, false, .None}
	}
	if len(arguments) > max(int) - len(data.generic_arguments) ||
	   text_size > max(int) - len(data.pool) ||
	   u64(len(data.generic_arguments)) + u64(len(arguments)) > u64(max(u32)) ||
	   u64(len(data.pool)) + u64(text_size) > u64(max(u32)) ||
	   len(data.generic_instances) == max(int) || u64(len(data.generic_instances)) >= u64(max(u32)) {
		return 0, false, .Too_Large
	}
	if data.generic_instances == nil {
		items, allocation_error := make([dynamic]Retained_Generic_Instance, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return 0, false, .Allocation_Failed}
		data.generic_instances = items
	}
	if data.generic_arguments == nil {
		items, allocation_error := make([dynamic]Retained_Generic_Argument, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return 0, false, .Allocation_Failed}
		data.generic_arguments = items
	}
	if reserve(&data.generic_instances, len(data.generic_instances) + 1) != nil ||
	   reserve(&data.generic_arguments, len(data.generic_arguments) + len(arguments)) != nil ||
	   reserve(&data.pool, len(data.pool) + text_size) != nil {
		return 0, false, .Allocation_Failed
	}
	instance := Type_ID(0)
	if kind == .Record {
		instance, error = artifact_reserve_named(checker_data.artifact)
		if error != .None {return 0, false, error}
	}
	first := u32(len(data.generic_arguments))
	for argument in arguments {
		stored := Retained_Generic_Argument{mode = argument.mode, type = argument.type}
		if argument.mode == .Constant {
			value := checker_data.values[int(argument.exact) - 1].value
			stored.kind = value.kind
			stored.boolean = value.boolean
			stored.string16_null = value.string16_null
			stored.string_off = u32(len(data.pool))
			stored.string_len = u32(len(value.string_value))
			append(&data.pool, value.string_value)
			for part, i in value.components {
				stored.components[i] = {part.kind, part.float, u32(len(data.pool)), u32(len(part.text))}
				append(&data.pool, part.text)
			}
		}
		append(&data.generic_arguments, stored)
	}
	append(&data.generic_instances, Retained_Generic_Instance{
		owner = owner, type = instance, first = first, count = u32(len(arguments)), state = .Resolving, kind = kind,
	})
	return len(data.generic_instances) - 1, true, .None
}

@(private="package", require_results)
retained_generic_instance_state :: proc(artifact: Artifact, instance: Type_ID) -> (Retained_Generic_Instance_State, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if instance == 0 || u64(instance) > u64(len(data.types)) {return {}, .Invalid_Type}
	for record in data.generic_instances {
		if record.kind == .Record && record.type == instance {return record.state, .None}
	}
	return {}, .Unresolved
}

@(private="package", require_results)
retained_generic_instance_transition :: proc(artifact: Artifact, instance: Type_ID, from, to: Retained_Generic_Instance_State) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if instance == 0 || u64(instance) > u64(len(data.types)) {return .Invalid_Type}
	for &record in data.generic_instances {
		if record.kind != .Record || record.type != instance {continue}
		if record.state != from || data.types[int(instance) - 1].elem_a != 0 {return .Invalid_Value}
		record.state = to
		return .None
	}
	return .Unresolved
}

@(private="package", require_results)
retained_generic_instance_suspend :: proc(artifact: Artifact, instance: Type_ID) -> Error {
	return retained_generic_instance_transition(artifact, instance, .Resolving, .Incomplete)
}

@(private="package", require_results)
retained_generic_instance_resume :: proc(artifact: Artifact, instance: Type_ID) -> Error {
	return retained_generic_instance_transition(artifact, instance, .Incomplete, .Resolving)
}

@(private="package", require_results)
retained_generic_instance_complete :: proc(artifact: Artifact, instance, base: Type_ID) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if instance == 0 || u64(instance) > u64(len(data.types)) ||
	   base == 0 || u64(base) > u64(len(data.types)) {return .Invalid_Type}
	if data.types[int(base) - 1].kind != .Struct && data.types[int(base) - 1].kind != .Union {return .Invalid_Kind}
	for &record in data.generic_instances {
		if record.kind != .Record || record.type != instance {continue}
		if record.state != .Resolving {return .Invalid_Value}
		if complete_error := artifact_complete_named(artifact, instance, base); complete_error != .None {
			return complete_error
		}
		record.state = .Complete
		return .None
	}
	return .Unresolved
}

@(private="package", require_results)
retained_generic_procedure_state :: proc(artifact: Artifact, instance: Retained_Generic_Procedure_Instance_ID) -> (Retained_Generic_Instance_State, Type_ID, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, 0, error}
	if instance == 0 || u64(instance) > u64(len(data.generic_instances)) {return {}, 0, .Invalid_Value}
	record := data.generic_instances[int(instance) - 1]
	if record.kind != .Procedure {return {}, 0, .Invalid_Kind}
	return record.state, record.type, .None
}

@(private="package", require_results)
retained_generic_procedure_transition :: proc(artifact: Artifact, instance: Retained_Generic_Procedure_Instance_ID, from, to: Retained_Generic_Instance_State) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if instance == 0 || u64(instance) > u64(len(data.generic_instances)) {return .Invalid_Value}
	record := &data.generic_instances[int(instance) - 1]
	if record.kind != .Procedure {return .Invalid_Kind}
	if record.state != from || record.type != 0 {return .Invalid_Value}
	record.state = to
	return .None
}

@(private="package", require_results)
retained_generic_procedure_suspend :: proc(artifact: Artifact, instance: Retained_Generic_Procedure_Instance_ID) -> Error {
	return retained_generic_procedure_transition(artifact, instance, .Resolving, .Incomplete)
}

@(private="package", require_results)
retained_generic_procedure_resume :: proc(artifact: Artifact, instance: Retained_Generic_Procedure_Instance_ID) -> Error {
	return retained_generic_procedure_transition(artifact, instance, .Incomplete, .Resolving)
}

@(private="package", require_results)
retained_generic_procedure_complete :: proc(artifact: Artifact, instance: Retained_Generic_Procedure_Instance_ID, signature: Type_ID) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if instance == 0 || u64(instance) > u64(len(data.generic_instances)) {return .Invalid_Value}
	if signature == 0 || u64(signature) > u64(len(data.types)) {return .Invalid_Type}
	if data.types[int(signature) - 1].kind != .Proc || !data.types[int(signature) - 1].retained_proc {
		return .Invalid_Kind
	}
	record := &data.generic_instances[int(instance) - 1]
	if record.kind != .Procedure {return .Invalid_Kind}
	if record.state != .Resolving || record.type != 0 {return .Invalid_Value}
	record.type = signature
	record.state = .Complete
	return .None
}

@(private="package", require_results)
retained_generic_validate_instances :: proc(data: ^Artifact_Data) -> Error {
	for record in data.generic_instances {
		if record.owner == 0 || u64(record.owner) > u64(len(data.symbols)) ||
		   record.type == 0 || u64(record.type) > u64(len(data.types)) ||
		   u64(record.first) + u64(record.count) > u64(len(data.generic_arguments)) {
			return .Dangling_Reference
		}
		if record.state != .Complete {return .Invalid_Value}
		switch record.kind {
		case .Record:
			if !is_reserved_named(data, record.type) ||
			   data.types[int(record.type) - 1].elem_a == 0 {return .Invalid_Value}
		case .Procedure:
			if data.symbols[int(record.owner) - 1].kind != .Procedure ||
			   data.types[int(record.type) - 1].kind != .Proc ||
			   !data.types[int(record.type) - 1].retained_proc {return .Invalid_Value}
		}
		for argument in data.generic_arguments[int(record.first):int(record.first) + int(record.count)] {
			if argument.type == 0 || u64(argument.type) > u64(len(data.types)) {return .Dangling_Reference}
			if argument.mode == .Constant {
				_, error := retained_generic_exact(data, argument)
				if error != .None {return error}
			} else if argument.mode != .Type {
				return .Invalid_Kind
			}
		}
	}
	return .None
}
