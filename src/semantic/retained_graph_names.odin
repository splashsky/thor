package semantic

import "../diagnostic"
import "core:mem"

@(private="package")
Retained_Name_Snapshot :: struct {
	name_off, name_len: u32,
	scope: Scope_ID,
	import_name, private: bool,
}

@(private="package")
Retained_Name_Index :: struct {
	allocator: mem.Allocator,
	slots: []Symbol_ID,
	symbols: [dynamic]Retained_Name_Snapshot,
	usings: [dynamic]Using_Edge,
	direct_collision: bool,
}

@(private="package")
retained_name_snapshot :: proc "contextless" (symbol: Symbol) -> Retained_Name_Snapshot {
	return {symbol.name_off, symbol.name_len, symbol.scope, symbol.kind == .Import_Name, symbol.private}
}

@(private="package")
retained_name_index_destroy :: proc(index: ^Retained_Name_Index) {
	if index.slots != nil {delete(index.slots, index.allocator)}
	if index.symbols != nil {delete(index.symbols)}
	if index.usings != nil {delete(index.usings)}
	index^ = {}
}

@(private="package", require_results)
retained_name_hash :: proc "contextless" (scope: Scope_ID, name: string) -> u64 {
	hash := (u64(14695981039346656037) ~ u64(scope)) * u64(1099511628211)
	for byte in name {hash = (hash ~ u64(byte)) * u64(1099511628211)}
	return hash
}

@(private="package", require_results)
retained_name_index_add :: proc(data: ^Artifact_Data, slots: []Symbol_ID, id: Symbol_ID) -> bool {
	symbol := data.symbols[int(id) - 1]
	if symbol.kind == .Import_Name && data.scopes[int(symbol.scope) - 1].kind != .File {return false}
	name := member_name(data, symbol)
	if name == "" {return false}
	position := int(retained_name_hash(symbol.scope, name) % u64(len(slots)))
	for slots[position] != 0 {
		previous := data.symbols[int(slots[position]) - 1]
		if previous.scope == symbol.scope && member_name(data, previous) == name {return true}
		position = (position + 1) % len(slots)
	}
	slots[position] = id
	return false
}

@(private="package", require_results)
retained_name_index_rebuild :: proc(index: ^Retained_Name_Index, data: ^Artifact_Data) -> Error {
	if len(data.symbols) > (max(int) - 32) / 4 {return .Too_Large}
	capacity := max(32, 4 * len(data.symbols) + 32)
	slots, allocation_error := make([]Symbol_ID, capacity, index.allocator)
	if allocation_error != nil || len(slots) != capacity {return .Allocation_Failed}
	if reserve(&index.symbols, len(data.symbols)) != nil || reserve(&index.usings, len(data.usings)) != nil {
		delete(slots, index.allocator)
		return .Allocation_Failed
	}
	clear(&index.symbols)
	clear(&index.usings)
	index.direct_collision = false
	for symbol, i in data.symbols {
		append(&index.symbols, retained_name_snapshot(symbol))
		if retained_name_index_add(data, slots, Symbol_ID(i + 1)) {index.direct_collision = true}
	}
	for edge in data.usings {append(&index.usings, edge)}
	if index.slots != nil {delete(index.slots, index.allocator)}
	index.slots = slots
	return .None
}

@(private="package", require_results)
retained_name_index_init :: proc(index: ^Retained_Name_Index, artifact: Artifact, allocator: mem.Allocator) -> Error {
	data, error := artifact_data(artifact)
	if error != .None {return error}
	index.allocator = allocator
	index.symbols = make([dynamic]Retained_Name_Snapshot, 0, 0, allocator)
	index.usings = make([dynamic]Using_Edge, 0, 0, allocator)
	return retained_name_index_rebuild(index, data)
}

@(private="package", require_results)
retained_name_index_initial_validate :: proc(
	index: ^Retained_Name_Index, artifact: Artifact,
	messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8,
) -> (int, Error) {
	if !index.direct_collision && len(index.usings) == 0 {return 0, .None}
	return validate_names(artifact, messages, labels, text)
}

@(private="package", require_results)
retained_program_name_findings :: proc(
	artifact: Artifact, sink: ^Retained_Diagnostic_Sink, files: []Retained_Declaration_File,
	capacity, text_capacity: int, allocator: mem.Allocator,
) -> (Retained_Program_Result, Error) {
	if capacity < 0 || text_capacity < 0 {return {}, .Invalid_Value}
	message_size, label_size, text_size := min(capacity, 8), min(capacity, 16), min(text_capacity, 256)
	for {
		messages := make([]diagnostic.Message, message_size, allocator)
		labels := make([]diagnostic.Label, label_size, allocator)
		text := make([]u8, text_size, allocator)
		if len(messages) != message_size || len(labels) != label_size || len(text) != text_size {
			if text != nil {delete(text, allocator)}
			if labels != nil {delete(labels, allocator)}
			if messages != nil {delete(messages, allocator)}
			return {}, .Allocation_Failed
		}
		count, error := validate_names(artifact, messages, labels, text)
		if error != .Exhausted {
			if error == .None {
				if count == 0 {
					error = .Invalid_Value
				} else {
					error = retained_program_release_held(sink, messages[:count])
				}
			}
			if text != nil {delete(text, allocator)}
			if labels != nil {delete(labels, allocator)}
			if messages != nil {delete(messages, allocator)}
			if error != .None && error != .Diagnostic_Limit {return {}, error}
			return retained_program_recorded(.Names, .Name, sink, files)
		}
		if text != nil {delete(text, allocator)}
		if labels != nil {delete(labels, allocator)}
		if messages != nil {delete(messages, allocator)}
		if count == message_size {
			if message_size == capacity {return {}, .Exhausted}
			message_size += min(capacity - message_size, max(1, message_size))
		} else if count >= label_size / 2 && label_size < capacity {
			label_size += min(capacity - label_size, max(1, label_size))
		} else if text_size < text_capacity {
			text_size += min(text_capacity - text_size, max(1, text_size))
		} else if label_size < capacity {
			label_size += min(capacity - label_size, max(1, label_size))
		} else {
			return {}, .Exhausted
		}
	}
}

@(private="package", require_results)
retained_name_index_grow :: proc(index: ^Retained_Name_Index, data: ^Artifact_Data) -> Error {
	capacity := len(index.slots)
	for len(data.symbols) > capacity / 2 {
		if capacity > max(int) / 2 {return .Too_Large}
		capacity *= 2
	}
	slots, allocation_error := make([]Symbol_ID, capacity, index.allocator)
	if allocation_error != nil || len(slots) != capacity {return .Allocation_Failed}
	for i in 0..<len(index.symbols) {
		_ = retained_name_index_add(data, slots, Symbol_ID(i + 1))
	}
	delete(index.slots, index.allocator)
	index.slots = slots
	return .None
}

@(private="package", require_results)
retained_name_index_validate :: proc(
	index: ^Retained_Name_Index, artifact: Artifact,
	messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8,
) -> (int, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	fallback := len(data.symbols) < len(index.symbols) || len(data.usings) != len(index.usings)
	if !fallback {
		for symbol, i in data.symbols[:len(index.symbols)] {
			if retained_name_snapshot(symbol) != index.symbols[i] {fallback = true; break}
		}
	}
	if !fallback {
		for edge, i in data.usings {
			if edge != index.usings[i] {fallback = true; break}
		}
	}
	if !fallback {
		for symbol in data.symbols[len(index.symbols):] {
			for edge in data.usings {
				if edge.scope == symbol.scope || edge.target == symbol.scope {fallback = true; break}
			}
			if fallback {break}
		}
	}
	if !fallback && len(data.symbols) > len(index.slots) / 2 {
		if grow_error := retained_name_index_grow(index, data); grow_error != .None {return 0, grow_error}
	}
	if !fallback {
		if reserve(&index.symbols, len(data.symbols)) != nil {return 0, .Allocation_Failed}
		start := len(index.symbols)
		for symbol, i in data.symbols[start:] {
			if retained_name_index_add(data, index.slots, Symbol_ID(start + i + 1)) {
				fallback = true
				break
			}
			append(&index.symbols, retained_name_snapshot(symbol))
		}
	}
	if !fallback {return 0, .None}
	count, check_error := validate_names(artifact, messages, labels, text)
	if check_error != .None || count != 0 {return count, check_error}
	if rebuild_error := retained_name_index_rebuild(index, data); rebuild_error != .None {return 0, rebuild_error}
	return 0, .None
}
