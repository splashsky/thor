package codegen

import "core:mem"

import "../ir"
import "../machine"
import "../target"

Error :: enum {
	None,
	Invalid_Allocator,
	Invalid_Target,
	Invalid_Module,
	Too_Large,
	Allocation_Failed,
}

@(private="package")
emit_leaf :: proc(allocator: mem.Allocator, module: ir.Module, reason: ir.Root_Reason, name_bytes: u32, code: []u8) -> (machine.Artifact, Result, Error) {
	root: machine.Root_Reason
	switch reason {
	case .Entry: root = .Entry
	case .Export: root = .Export
	case .Entry_Export: root = .Entry_Export
	case .Dependency: root = .Dependency
	case .Invalid: return nil, {}, .Invalid_Module
	}
	name, name_error := make([]u8, int(name_bytes), allocator)
	if name_error != nil || len(name) != int(name_bytes) {delete(name, allocator); return nil, {}, .Allocation_Failed}
	defer delete(name, allocator)
	if ir.copy_root_name(module, name) != .None {return nil, {}, .Invalid_Module}
	artifact, error := machine.create_text(allocator, code, string(name), root)
	if error != .None {
		#partial switch error {
		case .Invalid_Allocator: return nil, {}, .Invalid_Allocator
		case .Too_Large: return nil, {}, .Too_Large
		case .Allocation_Failed: return nil, {}, .Allocation_Failed
		case: return nil, {}, .Invalid_Module
		}
	}
	return artifact, Result{1}, .None
}

@(require_results)
emit_i32_return :: proc(allocator: mem.Allocator, description: target.Description, module: ir.Module) -> (machine.Artifact, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	info, info_error := ir.i32_return_info(module)
	if info_error != .None || info.entry == 0 || info.value == 0 || info.convention != .C || info.name_bytes == 0 {return nil, {}, .Invalid_Module}
	bits := u32(info.constant)
	code := [6]u8{0xb8, u8(bits & 0xff), u8((bits >> 8) & 0xff), u8((bits >> 16) & 0xff), u8(bits >> 24), 0xc3}
	return emit_leaf(allocator, module, info.root, info.name_bytes, code[:])
}

@(require_results)
emit_void_return :: proc(allocator: mem.Allocator, description: target.Description, module: ir.Module) -> (machine.Artifact, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	info, info_error := ir.void_return_info(module)
	if info_error != .None || info.entry == 0 || info.convention != .C || info.name_bytes == 0 {return nil, {}, .Invalid_Module}
	code := [1]u8{0xc3}
	return emit_leaf(allocator, module, info.root, info.name_bytes, code[:])
}

@(private="package")
emit_direct_call :: proc(allocator: mem.Allocator, module: ir.Module, reason: ir.Root_Reason, name_bytes, callee_bytes: u32) -> (machine.Artifact, Result, Error) {
	root: machine.Root_Reason
	switch reason {
	case .Entry: root = .Entry
	case .Export: root = .Export
	case .Entry_Export: root = .Entry_Export
	case .Dependency: root = .Dependency
	case .Invalid: return nil, {}, .Invalid_Module
	}
	name, name_error := make([]u8, int(name_bytes), allocator)
	if name_error != nil || len(name) != int(name_bytes) {delete(name, allocator); return nil, {}, .Allocation_Failed}
	defer delete(name, allocator)
	callee, callee_error := make([]u8, int(callee_bytes), allocator)
	if callee_error != nil || len(callee) != int(callee_bytes) {delete(callee, allocator); return nil, {}, .Allocation_Failed}
	defer delete(callee, allocator)
	if ir.copy_root_name(module, name) != .None || ir.copy_callee_name(module, callee) != .None {return nil, {}, .Invalid_Module}
	code := [14]u8{0x48, 0x83, 0xec, 0x28, 0xe8, 0, 0, 0, 0, 0x48, 0x83, 0xc4, 0x28, 0xc3}
	names := [1]string{string(callee)}
	fixups := [1]machine.Fixup{{1, 5, 2, 0, .PC_Relative_32}}
	stack := machine.Win64_Stack{prologue_bytes = 4, allocation_end = 4, stack_bytes = 40}
	artifact, error := machine.create_text_with_externals(allocator, code[:], string(name), root, names[:], fixups[:], stack)
	if error != .None {
		#partial switch error {
		case .Invalid_Allocator: return nil, {}, .Invalid_Allocator
		case .Too_Large: return nil, {}, .Too_Large
		case .Allocation_Failed: return nil, {}, .Allocation_Failed
		case: return nil, {}, .Invalid_Module
		}
	}
	return artifact, Result{1}, .None
}

@(require_results)
emit_i32_call :: proc(allocator: mem.Allocator, description: target.Description, module: ir.Module) -> (machine.Artifact, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	info, info_error := ir.i32_call_info(module)
	if info_error != .None || info.entry == 0 || info.value == 0 || info.convention != .C || info.name_bytes == 0 || info.callee_bytes == 0 {return nil, {}, .Invalid_Module}
	return emit_direct_call(allocator, module, info.root, info.name_bytes, info.callee_bytes)
}

@(require_results)
emit_void_call :: proc(allocator: mem.Allocator, description: target.Description, module: ir.Module) -> (machine.Artifact, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	info, info_error := ir.void_call_info(module)
	if info_error != .None || info.entry == 0 || info.convention != .C || info.name_bytes == 0 || info.callee_bytes == 0 {return nil, {}, .Invalid_Module}
	return emit_direct_call(allocator, module, info.root, info.name_bytes, info.callee_bytes)
}
