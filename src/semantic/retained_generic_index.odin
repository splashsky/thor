package semantic

@(private="package", require_results)
retained_generic_declaration :: proc(data: ^Retained_Checker_Data, symbol: Symbol_ID) -> (Retained_Declaration, bool, Error) {
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, false, artifact_error}
	if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return {}, false, .None}
	if data.generic_declaration_index == nil {
		index, allocation_error := make([dynamic]int, 0, len(artifact.symbols), data.allocator)
		if allocation_error != nil {return {}, false, .Allocation_Failed}
		data.generic_declaration_index = index
	}
	for data.generic_declarations_indexed < len(data.declarations) {
		index := data.generic_declarations_indexed
		owner := data.declarations[index].collected.symbol
		if owner == 0 || u64(owner) > u64(len(artifact.symbols)) {return {}, false, .Invalid_Symbol}
		size := int(owner)
		if size > len(data.generic_declaration_index) {
			previous := len(data.generic_declaration_index)
			if resize(&data.generic_declaration_index, size) != nil {return {}, false, .Allocation_Failed}
			for i in previous..<size {data.generic_declaration_index[i] = 0}
		}
		if data.generic_declaration_index[size - 1] != 0 {return {}, false, .Invalid_Value}
		data.generic_declaration_index[size - 1] = index + 1
		data.generic_declarations_indexed += 1
	}
	if int(symbol) > len(data.generic_declaration_index) {return {}, false, .None}
	index := data.generic_declaration_index[int(symbol) - 1]
	if index == 0 {return {}, false, .None}
	if index > len(data.declarations) || data.declarations[index - 1].collected.symbol != symbol {
		return {}, false, .Invalid_Value
	}
	return data.declarations[index - 1], true, .None
}
