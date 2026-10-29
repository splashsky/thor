package semantic

// One caller-rendered procedure signature stored in the artifact text pool.
@(private="package")
Proc_Signature_Text :: struct {
	procedure: Type_ID,
	text_off: u32,
	text_len: u32,
}

// Records a procedure signature after the caller has rendered its written form.
@(require_results)
artifact_proc_signature_text :: proc(artifact: Artifact, procedure: Type_ID, text: string) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return data_error }
	if procedure == 0 || u64(procedure) > u64(len(data.types)) { return .Invalid_Type }
	if data.types[int(procedure) - 1].kind != .Proc { return .Invalid_Kind }
	if len(text) == 0 { return .Invalid_Value }
	for entry in data.proc_signatures { if entry.procedure == procedure { return .Invalid_Value } }
	if u64(len(data.proc_signatures)) >= u64(max(u32)) || u64(len(data.pool)) + u64(len(text)) > u64(max(u32)) { return .Too_Large }
	if reserve(&data.pool, len(data.pool) + len(text)) != nil || reserve(&data.proc_signatures, len(data.proc_signatures) + 1) != nil { return .Allocation_Failed }
	offset := u32(len(data.pool))
	append(&data.pool, text)
	append(&data.proc_signatures, Proc_Signature_Text{procedure = procedure, text_off = offset, text_len = u32(len(text))})
	return .None
}

@(private="package", require_results)
proc_signature_text :: proc(data: ^Artifact_Data, procedure: Type_ID) -> (text: string, found: bool) {
	for entry in data.proc_signatures {
		if entry.procedure != procedure { continue }
		if u64(entry.text_off) + u64(entry.text_len) > u64(len(data.pool)) { return "", false }
		return string(data.pool[entry.text_off:entry.text_off + entry.text_len]), true
	}
	return "", false
}
