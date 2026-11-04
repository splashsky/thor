package semantic

@(private="package")
Retained_Proc_Target_Features :: struct {
	procedure: Type_ID,
	required_off, required_len: u32,
	enabled_off, enabled_len: u32,
}

@(private="package", require_results)
retained_proc_set_target_features :: proc(artifact: Artifact, procedure: Type_ID, required, enabled: string) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if procedure == 0 || u64(procedure) > u64(len(data.types)) {return .Invalid_Type}
	info := data.types[int(procedure) - 1]
	if info.kind != .Proc || !info.retained_proc {return .Invalid_Kind}
	if len(required) != 0 && len(enabled) != 0 {return .Invalid_Value}
	for record in data.proc_target_features {
		if record.procedure != procedure {continue}
		if u64(record.required_off) + u64(record.required_len) > u64(len(data.pool)) ||
		   u64(record.enabled_off) + u64(record.enabled_len) > u64(len(data.pool)) {return .Dangling_Reference}
		if pool_text(data, record.required_off, record.required_len) == required &&
		   pool_text(data, record.enabled_off, record.enabled_len) == enabled {return .None}
		return .Invalid_Value
	}
	if len(required) == 0 && len(enabled) == 0 {return .None}
	if len(required) > max(int) - len(enabled) {return .Too_Large}
	length := len(required) + len(enabled)
	if u64(len(data.pool)) > u64(max(u32)) ||
	   u64(length) > u64(max(u32)) - u64(len(data.pool)) ||
	   length > max(int) - len(data.pool) || len(data.proc_target_features) == max(int) {
		return .Too_Large
	}
	text, allocation_error := make([]u8, length, data.allocator)
	if allocation_error != nil || len(text) != length {delete(text, data.allocator); return .Allocation_Failed}
	defer delete(text, data.allocator)
	copy(text[:len(required)], required)
	copy(text[len(required):], enabled)
	if data.proc_target_features == nil {
		items, table_error := make([dynamic]Retained_Proc_Target_Features, 0, 4, data.allocator)
		if table_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.proc_target_features = items
	}
	if reserve(&data.proc_target_features, len(data.proc_target_features) + 1) != nil ||
	   reserve(&data.pool, len(data.pool) + length) != nil {
		return .Allocation_Failed
	}
	offset := u32(len(data.pool))
	append(&data.pool, ..text)
	append(&data.proc_target_features, Retained_Proc_Target_Features{
		procedure = procedure,
		required_off = offset, required_len = u32(len(required)),
		enabled_off = offset + u32(len(required)), enabled_len = u32(len(enabled)),
	})
	return .None
}

@(private="package", require_results)
retained_proc_target_features :: proc(artifact: Artifact, procedure: Type_ID, required_out, enabled_out: []u8) -> (required_length, enabled_length: int, error: Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return 0, 0, data_error}
	base, base_error := retained_underlying_type(artifact, procedure)
	if base_error != .None {return 0, 0, base_error}
	info := data.types[int(base) - 1]
	if info.kind != .Proc || !info.retained_proc {return 0, 0, .Invalid_Kind}
	for record in data.proc_target_features {
		if record.procedure != base {continue}
		if u64(record.required_off) + u64(record.required_len) > u64(len(data.pool)) ||
		   u64(record.enabled_off) + u64(record.enabled_len) > u64(len(data.pool)) {return 0, 0, .Dangling_Reference}
		required_length, enabled_length = int(record.required_len), int(record.enabled_len)
		if len(required_out) < required_length || len(enabled_out) < enabled_length {
			return required_length, enabled_length, .Too_Small
		}
		copy(required_out, data.pool[int(record.required_off):int(record.required_off) + required_length])
		copy(enabled_out, data.pool[int(record.enabled_off):int(record.enabled_off) + enabled_length])
		return required_length, enabled_length, .None
	}
	return 0, 0, .None
}
