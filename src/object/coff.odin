package object

import "core:mem"

import "../machine"
import "../target"

COFF :: Format(1)

Error :: enum {
	None,
	Invalid_Allocator,
	Invalid_Target,
	Invalid_Artifact,
	Too_Large,
	Allocation_Failed,
	Insufficient_Buffer,
}

Info :: struct {
	format: Format,
	bytes: u32,
}

Root_Info :: struct {
	reason: machine.Root_Reason,
	name_bytes: u32,
}

@(private="package")
Object_Data :: struct {
	allocator: mem.Allocator,
	bytes: []u8,
	root: Root_Info,
	root_name_offset: int,
}

@(private="package")
coff_u16 :: proc(out: []u8, at: int, value: u16) {
	out[at] = u8(value & 0xff)
	out[at + 1] = u8(value >> 8)
}

@(private="package")
coff_u32 :: proc(out: []u8, at: int, value: u32) {
	out[at] = u8(value & 0xff)
	out[at + 1] = u8((value >> 8) & 0xff)
	out[at + 2] = u8((value >> 16) & 0xff)
	out[at + 3] = u8(value >> 24)
}

// Serializes the machine artifact's single retained text symbol as AMD64 COFF.
@(require_results)
create_coff :: proc(allocator: mem.Allocator, description: target.Description, input: machine.Artifact) -> (Artifact, Error) {
	if allocator.procedure == nil {return nil, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.object_format != "coff" || description.abi == "" || description.pointer_bits != 64 || description.byte_order != .Little {
		return nil, .Invalid_Target
	}
	info, info_error := machine.text_info(input)
	if info_error != .None || info.section == 0 || info.symbol == 0 || info.code_bytes == 0 || info.name_bytes == 0 || (info.root != .Entry && info.root != .Export && info.root != .Dependency && info.root != .Entry_Export) {
		return nil, .Invalid_Artifact
	}
	has_unwind := info.win64_stack.stack_bytes != 0
	if !has_unwind && (info.win64_stack.prologue_bytes != 0 || info.win64_stack.allocation_end != 0) {return nil, .Invalid_Artifact}
	symbol_count := u64(info.external_count) + 1
	if has_unwind {symbol_count += 1}
	if info.fixup_count > u32(max(u16)) - 1 || symbol_count > u64(max(int)) || symbol_count * 18 > u64(max(u32)) {return nil, .Too_Large}
	text_offset: u64 = 64
	if has_unwind {text_offset = 144}
	text_end := text_offset + u64(info.code_bytes)
	relocation_offset := text_end
	relocation_end := relocation_offset + u64(info.fixup_count) * 10
	xdata_offset: u64
	pdata_offset: u64
	pdata_relocation_offset: u64
	symbol_start := relocation_end
	if has_unwind {
		stack := info.win64_stack
		if stack.stack_bytes < 8 || stack.stack_bytes > 128 || stack.stack_bytes % 8 != 0 || stack.allocation_end == 0 || stack.allocation_end > stack.prologue_bytes || u32(stack.prologue_bytes) > info.code_bytes {return nil, .Invalid_Artifact}
		xdata_offset = ((relocation_end + 3) / 4) * 4
		pdata_offset = xdata_offset + 8
		pdata_relocation_offset = pdata_offset + 12
		symbol_start = pdata_relocation_offset + 30
	}
	symbol_offset := ((symbol_start + 3) / 4) * 4
	string_bytes: u64 = 4
	if info.name_bytes > 8 {string_bytes += u64(info.name_bytes) + 1}
	for i in 0..<int(info.external_count) {
		size, size_error := machine.external_name_size(input, machine.Symbol_ID(i + 2))
		if size_error != .None || size == 0 {return nil, .Invalid_Artifact}
		if size > 8 {string_bytes += u64(size) + 1}
		if string_bytes > u64(max(u32)) {return nil, .Too_Large}
	}
	total := symbol_offset + symbol_count * 18 + string_bytes
	if total > u64(max(u32)) || total > u64(max(int)) {return nil, .Too_Large}
	data, data_error := new(Object_Data, allocator)
	if data_error != nil || data == nil {return nil, .Allocation_Failed}
	data.allocator = allocator
	artifact := Artifact(data)
	ok := false
	defer if !ok {destroy_artifact(&artifact)}
	bytes, bytes_error := make([]u8, int(total), allocator)
	data.bytes = bytes
	if bytes_error != nil || len(bytes) != int(total) {return nil, .Allocation_Failed}
	for &byte in bytes {byte = 0}
	coff_u16(bytes, 0, 0x8664)
	coff_u16(bytes, 2, 3 if has_unwind else 1)
	coff_u32(bytes, 8, u32(symbol_offset))
	coff_u32(bytes, 12, u32(symbol_count))
	copy(bytes[20:28], ".text")
	coff_u32(bytes, 36, info.code_bytes)
	coff_u32(bytes, 40, u32(text_offset))
	if info.fixup_count > 0 {coff_u32(bytes, 44, u32(relocation_offset))}
	coff_u16(bytes, 52, u16(info.fixup_count))
	coff_u32(bytes, 56, 0x60500020)
	if has_unwind {
		copy(bytes[60:68], ".xdata")
		coff_u32(bytes, 76, 8)
		coff_u32(bytes, 80, u32(xdata_offset))
		coff_u32(bytes, 96, 0x40300040)
		copy(bytes[100:108], ".pdata")
		coff_u32(bytes, 116, 12)
		coff_u32(bytes, 120, u32(pdata_offset))
		coff_u32(bytes, 124, u32(pdata_relocation_offset))
		coff_u16(bytes, 132, 3)
		coff_u32(bytes, 136, 0x40300040)
		bytes[int(xdata_offset)] = 1
		bytes[int(xdata_offset) + 1] = info.win64_stack.prologue_bytes
		bytes[int(xdata_offset) + 2] = 1
		bytes[int(xdata_offset) + 4] = info.win64_stack.allocation_end
		bytes[int(xdata_offset) + 5] = u8(((info.win64_stack.stack_bytes - 8) / 8) << 4) | 2
		coff_u32(bytes, int(pdata_offset) + 4, info.code_bytes)
		for i in 0..<3 {
			at := int(pdata_relocation_offset) + i * 10
			coff_u32(bytes, at, u32(i * 4))
			if i == 2 {coff_u32(bytes, at + 4, info.external_count + 1)}
			coff_u16(bytes, at + 8, 0x0003)
		}
	}
	if machine.copy_text(input, info.section, bytes[int(text_offset):int(text_end)]) != .None {return nil, .Invalid_Artifact}
	for i in 0..<int(info.fixup_count) {
		fixup, fixup_error := machine.fixup_info(input, u32(i))
		if fixup_error != .None || fixup.kind != .PC_Relative_32 || fixup.section != info.section || fixup.offset > u64(info.code_bytes) || u64(info.code_bytes) - fixup.offset < 4 || fixup.symbol < 2 || u64(fixup.symbol) > u64(info.external_count) + 1 || fixup.addend < i64(min(i32)) || fixup.addend > i64(max(i32)) {return nil, .Invalid_Artifact}
		coff_u32(bytes, int(text_offset + fixup.offset), u32(i32(fixup.addend)))
		at := int(relocation_offset) + i * 10
		coff_u32(bytes, at, u32(fixup.offset))
		coff_u32(bytes, at + 4, u32(fixup.symbol) - 1)
		coff_u16(bytes, at + 8, 0x0004)
	}
	symbol := int(symbol_offset)
	strings := symbol + int(symbol_count) * 18
	string_used := 4
	if info.name_bytes <= 8 {
		if machine.copy_symbol_name(input, info.symbol, bytes[symbol:symbol + 8]) != .None {return nil, .Invalid_Artifact}
		data.root_name_offset = symbol
	} else {
		coff_u32(bytes, symbol + 4, u32(string_used))
		if machine.copy_symbol_name(input, info.symbol, bytes[strings + string_used:strings + string_used + int(info.name_bytes)]) != .None {return nil, .Invalid_Artifact}
		data.root_name_offset = strings + string_used
		string_used += int(info.name_bytes) + 1
	}
	data.root = {info.root, info.name_bytes}
	coff_u16(bytes, symbol + 12, 1)
	coff_u16(bytes, symbol + 14, 0x20)
	bytes[symbol + 16] = 2
	for i in 0..<int(info.external_count) {
		id := machine.Symbol_ID(i + 2)
		size, size_error := machine.external_name_size(input, id)
		if size_error != .None {return nil, .Invalid_Artifact}
		entry := symbol + (i + 1) * 18
		if size <= 8 {
			if machine.copy_symbol_name(input, id, bytes[entry:entry + 8]) != .None {return nil, .Invalid_Artifact}
		} else {
			coff_u32(bytes, entry + 4, u32(string_used))
			if machine.copy_symbol_name(input, id, bytes[strings + string_used:strings + string_used + int(size)]) != .None {return nil, .Invalid_Artifact}
			string_used += int(size) + 1
		}
		bytes[entry + 16] = 2
	}
	if has_unwind {
		entry := symbol + (int(info.external_count) + 1) * 18
		copy(bytes[entry:entry + 8], ".xdata")
		coff_u16(bytes, entry + 12, 2)
		bytes[entry + 16] = 3
	}
	coff_u32(bytes, strings, u32(string_bytes))
	ok = true
	return artifact, .None
}

destroy_artifact :: proc(artifact: ^Artifact) {
	if artifact == nil || artifact^ == nil {return}
	data := (^Object_Data)(artifact^)
	allocator := data.allocator
	delete(data.bytes, allocator)
	free(data, allocator)
	artifact^ = nil
}

@(require_results)
artifact_info :: proc(artifact: Artifact) -> (Info, Error) {
	if artifact == nil {return {}, .Invalid_Artifact}
	data := (^Object_Data)(artifact)
	return Info{COFF, u32(len(data.bytes))}, .None
}

@(require_results)
copy_bytes :: proc(artifact: Artifact, out: []u8) -> Error {
	if artifact == nil {return .Invalid_Artifact}
	data := (^Object_Data)(artifact)
	if len(out) < len(data.bytes) {return .Insufficient_Buffer}
	copy(out, data.bytes)
	return .None
}

@(require_results)
root_info :: proc(artifact: Artifact) -> (Root_Info, Error) {
	if artifact == nil {return {}, .Invalid_Artifact}
	return (^Object_Data)(artifact).root, .None
}

@(require_results)
copy_root_name :: proc(artifact: Artifact, out: []u8) -> Error {
	if artifact == nil {return .Invalid_Artifact}
	data := (^Object_Data)(artifact)
	count := int(data.root.name_bytes)
	if len(out) < count {return .Insufficient_Buffer}
	copy(out, data.bytes[data.root_name_offset:data.root_name_offset + count])
	return .None
}
