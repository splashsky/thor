package semantic

@(private="package")
Scope_Name_Slot :: struct {
	first, exported: Symbol_ID,
}

@(private="package", require_results)
scope_name_hash :: proc "contextless" (scope: Scope_ID, name: string) -> u64 {
	hash := (u64(14695981039346656037) ~ u64(scope)) * u64(1099511628211)
	for byte in name {hash = (hash ~ u64(byte)) * u64(1099511628211)}
	return hash
}

@(private="package", require_results)
scope_name_slot :: proc "contextless" (data: ^Artifact_Data, slots: []Scope_Name_Slot, scope: Scope_ID, name: string) -> int {
	position := int(scope_name_hash(scope, name) % u64(len(slots)))
	for slots[position].first != 0 {
		symbol := data.symbols[int(slots[position].first) - 1]
		if symbol.scope == scope && member_name(data, symbol) == name {return position}
		position = (position + 1) % len(slots)
	}
	return position
}

@(private="package", require_results)
scope_name_prepare :: proc(data: ^Artifact_Data, scope: Scope_ID, name: string) -> Error {
	if name == "" || is_blank(name) {return .None}
	if len(data.scope_names) != 0 {
		position := scope_name_slot(data, data.scope_names[:], scope, name)
		if data.scope_names[position].first != 0 {return .None}
		if data.scope_name_count < len(data.scope_names) / 2 {return .None}
	}
	capacity := 32
	if len(data.scope_names) != 0 {
		if len(data.scope_names) > max(int) / 2 {return .Too_Large}
		capacity = 2 * len(data.scope_names)
	}
	slots, allocation_error := make([dynamic]Scope_Name_Slot, capacity, capacity, data.allocator)
	if allocation_error != nil || len(slots) != capacity {delete(slots); return .Allocation_Failed}
	for slot in data.scope_names {
		if slot.first == 0 {continue}
		symbol := data.symbols[int(slot.first) - 1]
		position := scope_name_slot(data, slots[:], symbol.scope, member_name(data, symbol))
		slots[position] = slot
	}
	delete(data.scope_names)
	data.scope_names = slots
	return .None
}

@(private="package")
scope_name_insert :: proc(data: ^Artifact_Data, id: Symbol_ID) {
	symbol := data.symbols[int(id) - 1]
	name := member_name(data, symbol)
	if name == "" {return}
	position := scope_name_slot(data, data.scope_names[:], symbol.scope, name)
	slot := &data.scope_names[position]
	if slot.first == 0 {
		slot.first = id
		data.scope_name_count += 1
	}
	if !symbol.private && slot.exported == 0 {slot.exported = id}
}

@(private="package")
scope_name_remove :: proc(data: ^Artifact_Data, id: Symbol_ID) {
	symbol := data.symbols[int(id) - 1]
	name := member_name(data, symbol)
	if name == "" {return}
	position := scope_name_slot(data, data.scope_names[:], symbol.scope, name)
	if data.scope_names[position].exported == id {data.scope_names[position].exported = 0}
	if data.scope_names[position].first != id {return}
	data.scope_names[position] = {}
	data.scope_name_count -= 1
	next := (position + 1) % len(data.scope_names)
	for data.scope_names[next].first != 0 {
		slot := data.scope_names[next]
		data.scope_names[next] = {}
		moved := data.symbols[int(slot.first) - 1]
		destination := scope_name_slot(data, data.scope_names[:], moved.scope, member_name(data, moved))
		data.scope_names[destination] = slot
		next = (next + 1) % len(data.scope_names)
	}
}
