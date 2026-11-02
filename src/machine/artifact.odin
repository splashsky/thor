package machine

import "core:mem"

// An immutable, owned text section with one explicitly retained symbol.
Artifact :: distinct rawptr

Root_Reason :: enum {
	Invalid,
	Entry,
	Export,
	Dependency,
	Entry_Export,
}

Error :: enum {
	None,
	Invalid_Allocator,
	Invalid_Artifact,
	Invalid_Input,
	Too_Large,
	Allocation_Failed,
	Insufficient_Buffer,
}

Text_Info :: struct {
	section: Section_ID,
	symbol: Symbol_ID,
	code_bytes: u32,
	name_bytes: u32,
	root: Root_Reason,
	external_count: u32,
	fixup_count: u32,
	win64_stack: Win64_Stack,
}

Win64_Stack :: struct {
	prologue_bytes: u8,
	allocation_end: u8,
	stack_bytes: u16,
}

@(private="package")
Text_Data :: struct {
	allocator: mem.Allocator,
	code: []u8,
	name: []u8,
	root: Root_Reason,
	externals: []string,
	fixups: []Fixup,
	win64_stack: Win64_Stack,
}

@(require_results)
create_text :: proc(allocator: mem.Allocator, code: []u8, name: string, root: Root_Reason) -> (Artifact, Error) {
	return create_text_with_externals(allocator, code, name, root, nil, nil)
}

@(require_results)
create_text_with_externals :: proc(allocator: mem.Allocator, code: []u8, name: string, root: Root_Reason, externals: []string, fixups: []Fixup, win64_stack: Win64_Stack = {}) -> (Artifact, Error) {
	if allocator.procedure == nil {return nil, .Invalid_Allocator}
	if len(code) == 0 || len(name) == 0 || (root != .Entry && root != .Export && root != .Dependency && root != .Entry_Export) {return nil, .Invalid_Input}
	if u64(len(code)) > u64(max(u32)) || u64(len(name)) > u64(max(u32)) - 5 || u64(len(externals)) >= u64(max(u32)) || len(fixups) > int(max(u16)) - 1 {return nil, .Too_Large}
	if win64_stack.stack_bytes == 0 {
		if win64_stack.prologue_bytes != 0 || win64_stack.allocation_end != 0 {return nil, .Invalid_Input}
	} else if win64_stack.stack_bytes < 8 || win64_stack.stack_bytes > 128 || win64_stack.stack_bytes % 8 != 0 || win64_stack.allocation_end == 0 || win64_stack.allocation_end > win64_stack.prologue_bytes || int(win64_stack.prologue_bytes) > len(code) {return nil, .Invalid_Input}
	for byte in name {if byte == 0 {return nil, .Invalid_Input}}
	for external, i in externals {
		if len(external) == 0 || external == name {return nil, .Invalid_Input}
		if u64(len(external)) > u64(max(u32)) - 5 {return nil, .Too_Large}
		for byte in external {if byte == 0 {return nil, .Invalid_Input}}
		for earlier in externals[:i] {if external == earlier {return nil, .Invalid_Input}}
		used := false
		for fixup in fixups {if fixup.symbol == Symbol_ID(i + 2) {used = true; break}}
		if !used {return nil, .Invalid_Input}
	}
	for fixup, i in fixups {
		if fixup.section != 1 || fixup.kind != .PC_Relative_32 || fixup.symbol < 2 || u64(fixup.symbol) > u64(len(externals)) + 1 || fixup.offset > u64(len(code)) || u64(len(code)) - fixup.offset < 4 || fixup.addend < i64(min(i32)) || fixup.addend > i64(max(i32)) {return nil, .Invalid_Input}
		if i > 0 && fixup.offset < fixups[i - 1].offset + 4 {return nil, .Invalid_Input}
		for byte in code[int(fixup.offset):int(fixup.offset) + 4] {if byte != 0 {return nil, .Invalid_Input}}
	}
	data, data_error := new(Text_Data, allocator)
	if data_error != nil || data == nil {return nil, .Allocation_Failed}
	data.allocator = allocator
	artifact := Artifact(data)
	ok := false
	defer if !ok {destroy_artifact(&artifact)}
	code_copy, code_error := make([]u8, len(code), allocator)
	data.code = code_copy
	if code_error != nil || len(code_copy) != len(code) {return nil, .Allocation_Failed}
	name_copy, name_error := make([]u8, len(name), allocator)
	data.name = name_copy
	if name_error != nil || len(name_copy) != len(name) {return nil, .Allocation_Failed}
	copy(data.code, code)
	copy(data.name, name)
	data.root = root
	data.win64_stack = win64_stack
	if len(externals) > 0 {
		owned_externals, external_error := make([]string, len(externals), allocator)
		data.externals = owned_externals
		if external_error != nil || len(owned_externals) != len(externals) {return nil, .Allocation_Failed}
		for external, i in externals {
			owned, external_name_error := make([]u8, len(external), allocator)
			if external_name_error != nil || len(owned) != len(external) {delete(owned, allocator); return nil, .Allocation_Failed}
			copy(owned, external)
			data.externals[i] = string(owned)
		}
	}
	if len(fixups) > 0 {
		owned_fixups, fixup_error := make([]Fixup, len(fixups), allocator)
		data.fixups = owned_fixups
		if fixup_error != nil || len(owned_fixups) != len(fixups) {return nil, .Allocation_Failed}
		copy(data.fixups, fixups)
	}
	ok = true
	return artifact, .None
}

destroy_artifact :: proc(artifact: ^Artifact) {
	if artifact == nil || artifact^ == nil {return}
	data := (^Text_Data)(artifact^)
	allocator := data.allocator
	delete(data.code, allocator)
	delete(data.name, allocator)
	for external in data.externals {if external != "" {delete(external, allocator)}}
	delete(data.externals, allocator)
	delete(data.fixups, allocator)
	free(data, allocator)
	artifact^ = nil
}

@(require_results)
text_info :: proc(artifact: Artifact) -> (Text_Info, Error) {
	if artifact == nil {return {}, .Invalid_Artifact}
	data := (^Text_Data)(artifact)
	return Text_Info{1, 1, u32(len(data.code)), u32(len(data.name)), data.root, u32(len(data.externals)), u32(len(data.fixups)), data.win64_stack}, .None
}

@(require_results)
copy_text :: proc(artifact: Artifact, section: Section_ID, out: []u8) -> Error {
	if artifact == nil {return .Invalid_Artifact}
	if section != 1 {return .Invalid_Input}
	data := (^Text_Data)(artifact)
	if len(out) < len(data.code) {return .Insufficient_Buffer}
	copy(out, data.code)
	return .None
}

@(require_results)
copy_symbol_name :: proc(artifact: Artifact, symbol: Symbol_ID, out: []u8) -> Error {
	if artifact == nil {return .Invalid_Artifact}
	data := (^Text_Data)(artifact)
	if symbol == 1 {
		if len(out) < len(data.name) {return .Insufficient_Buffer}
		copy(out, data.name)
		return .None
	}
	if symbol < 2 || u64(symbol) > u64(len(data.externals)) + 1 {return .Invalid_Input}
	name := data.externals[int(symbol) - 2]
	if len(out) < len(name) {return .Insufficient_Buffer}
	copy(out, name)
	return .None
}

@(require_results)
external_name_size :: proc(artifact: Artifact, symbol: Symbol_ID) -> (u32, Error) {
	if artifact == nil {return 0, .Invalid_Artifact}
	data := (^Text_Data)(artifact)
	if symbol < 2 || u64(symbol) > u64(len(data.externals)) + 1 {return 0, .Invalid_Input}
	return u32(len(data.externals[int(symbol) - 2])), .None
}

@(require_results)
fixup_info :: proc(artifact: Artifact, index: u32) -> (Fixup, Error) {
	if artifact == nil {return {}, .Invalid_Artifact}
	data := (^Text_Data)(artifact)
	if u64(index) >= u64(len(data.fixups)) {return {}, .Invalid_Input}
	return data.fixups[int(index)], .None
}
