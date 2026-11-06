package semantic

@(require_results)
artifact_reserve_named :: proc(artifact: Artifact) -> (Type_ID, Error) {
	data, error := artifact_writable(artifact)
	if error != .None {return 0, error}
	if u64(len(data.types)) >= u64(max(u32)) {return 0, .Too_Large}
	if !retained_reserve(&data.types, len(data.types) + 1) ||
	   reserve(&data.named_types, len(data.named_types) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&data.types, Type_Info{kind = .Distinct})
	id := Type_ID(len(data.types))
	append(&data.named_types, id)
	return id, .None
}

@(require_results)
artifact_complete_named :: proc(artifact: Artifact, id, base: Type_ID) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if id == 0 || u64(id) > u64(len(data.types)) || !is_reserved_named(data, id) {return .Invalid_Type}
	if base == 0 || u64(base) > u64(len(data.types)) {return .Invalid_Type}
	if data.types[int(id) - 1].elem_a != 0 {return .Invalid_Value}
	current := base
	for _ in 0..=len(data.types) {
		if current == id {return .Invalid_Value}
		info := data.types[int(current) - 1]
		if info.kind != .Alias && info.kind != .Distinct || info.elem_a == 0 {
			data.types[int(id) - 1].elem_a = base
			return .None
		}
		if u64(info.elem_a) > u64(len(data.types)) {return .Dangling_Reference}
		current = info.elem_a
	}
	return .Invalid_Value
}

@(private="package", require_results)
is_reserved_named :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> bool {
	for named in data.named_types {
		if named == id {return true}
	}
	return false
}

@(private="package")
Named_Cycle_Frame :: struct {
	id: Type_ID,
	cursor: int,
}

@(private="package", require_results)
validate_named_inline_cycles :: proc(data: ^Artifact_Data) -> Error {
	if len(data.named_types) == 0 {return .None}
	if len(data.types) > max(int) / size_of(Named_Cycle_Frame) {return .Too_Large}
	states := make([]u8, len(data.types), data.allocator)
	if states == nil {return .Allocation_Failed}
	defer delete(states, data.allocator)
	stack := make([]Named_Cycle_Frame, len(data.types), data.allocator)
	if stack == nil {return .Allocation_Failed}
	defer delete(stack, data.allocator)
	for root in data.named_types {
		if root == 0 || u64(root) > u64(len(data.types)) || data.types[int(root) - 1].kind != .Distinct {
			return .Dangling_Reference
		}
		if states[int(root) - 1] == 2 {continue}
		stack[0] = {root, 0}
		states[int(root) - 1] = 1
		depth := 1
		for depth > 0 {
			frame := &stack[depth - 1]
			info := data.types[int(frame.id) - 1]
			next: Type_ID
			#partial switch info.kind {
			case .Alias, .Distinct, .Array, .Matrix:
				if frame.cursor == 0 {
					next = info.elem_a
					frame.cursor = 1
				}
			case .Struct, .Union:
				for frame.cursor < len(data.symbols) {
					symbol := data.symbols[frame.cursor]
					frame.cursor += 1
					if symbol.scope != info.members || symbol.kind != .Variable {continue}
					if info.kind == .Union && member_name(data, symbol) != "" {continue}
					if symbol.type == 0 {return .Dangling_Reference}
					next = symbol.type
					break
				}
			}
			if next == 0 {
				states[int(frame.id) - 1] = 2
				depth -= 1
				continue
			}
			if u64(next) > u64(len(data.types)) {return .Dangling_Reference}
			switch states[int(next) - 1] {
			case 1:
				return .Invalid_Value
			case 0:
				stack[depth] = {next, 0}
				states[int(next) - 1] = 1
				depth += 1
			case:
			}
		}
	}
	return .None
}
