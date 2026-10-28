package semantic

// Maps expanded call arguments to parameter goals without resolving binding
// violations. Names identify named parameters; unnamed arguments consume
// successive positional slots. Duplicate names retain their shared goal.
@(require_results)
proc_argument_goals :: proc(artifact: Artifact, callee: Type_ID, arguments: []Call_Argument, out: []Type_ID) -> Error {
	if len(out) < len(arguments) { return .Too_Large }
	canonical, canonical_error := type_identity(artifact, callee)
	if canonical_error != .None { return canonical_error }
	info, info_error := type_info(artifact, canonical)
	if info_error != .None { return info_error }
	if info.kind != .Proc { return .Invalid_Kind }
	data, data_error := artifact_data(artifact)
	if data_error != .None { return data_error }
	for symbol in data.symbols {
		if symbol.scope == info.params && symbol.type == 0 { return .Dangling_Reference }
	}
	position := 0
	for argument, index in arguments {
		out[index] = 0
		if len(argument.name) == 0 {
			param_index := 0
			for symbol in data.symbols {
				if symbol.scope != info.params { continue }
				if param_index == position { out[index] = symbol.type; break }
				param_index += 1
			}
			position += 1
		} else if argument.name != "_" {
			for symbol in data.symbols {
				if symbol.scope == info.params && member_name(data, symbol) == argument.name {
					out[index] = symbol.type
					break
				}
			}
		}
	}
	return .None
}
