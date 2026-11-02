package lower

import "core:mem"
import "core:strconv"

import "../ir"
import "../semantic"
import "../target"

Error :: enum {
	None,
	Invalid_Allocator,
	Invalid_Target,
	Invalid_Input,
	Unsupported,
	Too_Large,
	Allocation_Failed,
}

@(require_results)
constant_i32_return :: proc(allocator: mem.Allocator, artifact: semantic.Artifact, procedure: semantic.Symbol_ID, name: string, root: ir.Root_Reason, description: target.Description) -> (ir.Module, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	if len(name) == 0 || (root != .Entry && root != .Export && root != .Dependency && root != .Entry_Export) {return nil, {}, .Invalid_Input}
	returned, return_error := semantic.constant_return_info(artifact, procedure)
	if return_error != .None {return nil, {}, .Unsupported}
	cdecl, convention_error := semantic.published_proc_is_cdecl(artifact, procedure)
	if convention_error != .None || !cdecl {return nil, {}, .Unsupported}
	proc_type, proc_error := semantic.symbol_type(artifact, procedure)
	if proc_error != .None {return nil, {}, .Unsupported}
	parameters: [1]semantic.Type_ID
	count, param_error := semantic.proc_param_types(artifact, proc_type, parameters[:])
	if param_error != .None || count != 0 {return nil, {}, .Unsupported}
	base, base_error := semantic.type_identity(artifact, returned.result_type)
	if base_error != .None {return nil, {}, .Unsupported}
	type_info, type_error := semantic.type_info(artifact, base)
	if type_error != .None || type_info.kind != .Integer || !type_info.signed || type_info.bits != 32 {return nil, {}, .Unsupported}
	text, text_error := semantic.constant_text(artifact, returned.constant)
	if text_error != .None {return nil, {}, .Unsupported}
	value, value_ok := strconv.parse_i64(text, 10)
	if !value_ok || value < i64(min(i32)) || value > i64(max(i32)) {return nil, {}, .Unsupported}
	module, module_error := ir.create_i32_return(allocator, name, root, .C, i32(value), returned.span)
	if module_error != .None {
		#partial switch module_error {
		case .Invalid_Allocator: return nil, {}, .Invalid_Allocator
		case .Invalid_Input: return nil, {}, .Invalid_Input
		case .Too_Large: return nil, {}, .Too_Large
		case .Allocation_Failed: return nil, {}, .Allocation_Failed
		case: return nil, {}, .Unsupported
		}
	}
	return module, Result{1}, .None
}

@(require_results)
empty_void_return :: proc(allocator: mem.Allocator, artifact: semantic.Artifact, procedure: semantic.Symbol_ID, name: string, root: ir.Root_Reason, description: target.Description) -> (ir.Module, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	if len(name) == 0 || (root != .Entry && root != .Export && root != .Dependency && root != .Entry_Export) {return nil, {}, .Invalid_Input}
	empty, empty_error := semantic.empty_procedure_info(artifact, procedure)
	if empty_error != .None {return nil, {}, .Unsupported}
	cdecl, convention_error := semantic.published_proc_is_cdecl(artifact, procedure)
	if convention_error != .None || !cdecl {return nil, {}, .Unsupported}
	proc_type, proc_error := semantic.symbol_type(artifact, procedure)
	if proc_error != .None {return nil, {}, .Unsupported}
	count, param_error := semantic.proc_param_types(artifact, proc_type, nil)
	if param_error != .None || count != 0 {return nil, {}, .Unsupported}
	module, module_error := ir.create_void_return(allocator, name, root, .C, empty.span)
	if module_error != .None {
		#partial switch module_error {
		case .Invalid_Allocator: return nil, {}, .Invalid_Allocator
		case .Invalid_Input: return nil, {}, .Invalid_Input
		case .Too_Large: return nil, {}, .Too_Large
		case .Allocation_Failed: return nil, {}, .Allocation_Failed
		case: return nil, {}, .Unsupported
		}
	}
	return module, Result{1}, .None
}

@(require_results)
direct_i32_call :: proc(allocator: mem.Allocator, artifact: semantic.Artifact, procedure, callee: semantic.Symbol_ID, name, callee_name: string, root: ir.Root_Reason, description: target.Description) -> (ir.Module, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	if len(name) == 0 || len(callee_name) == 0 || name == callee_name || callee == 0 || (root != .Entry && root != .Export && root != .Dependency && root != .Entry_Export) {return nil, {}, .Invalid_Input}
	call, call_error := semantic.call_return_info(artifact, procedure)
	if call_error != .None {return nil, {}, .Unsupported}
	if call.callee != callee {return nil, {}, .Invalid_Input}
	for symbol in ([2]semantic.Symbol_ID{procedure, callee}) {
		cdecl, convention_error := semantic.published_proc_is_cdecl(artifact, symbol)
		if convention_error != .None || !cdecl {return nil, {}, .Unsupported}
		proc_type, proc_error := semantic.symbol_type(artifact, symbol)
		if proc_error != .None {return nil, {}, .Unsupported}
		count, param_error := semantic.proc_param_types(artifact, proc_type, nil)
		if param_error != .None || count != 0 {return nil, {}, .Unsupported}
	}
	base, base_error := semantic.type_identity(artifact, call.result_type)
	if base_error != .None {return nil, {}, .Unsupported}
	type_info, type_error := semantic.type_info(artifact, base)
	if type_error != .None || type_info.kind != .Integer || !type_info.signed || type_info.bits != 32 {return nil, {}, .Unsupported}
	module, module_error := ir.create_i32_call(allocator, name, callee_name, root, .C, call.span)
	if module_error != .None {
		#partial switch module_error {
		case .Invalid_Allocator: return nil, {}, .Invalid_Allocator
		case .Invalid_Input: return nil, {}, .Invalid_Input
		case .Too_Large: return nil, {}, .Too_Large
		case .Allocation_Failed: return nil, {}, .Allocation_Failed
		case: return nil, {}, .Unsupported
		}
	}
	return module, Result{1}, .None
}

@(require_results)
direct_void_call :: proc(allocator: mem.Allocator, artifact: semantic.Artifact, procedure, callee: semantic.Symbol_ID, name, callee_name: string, root: ir.Root_Reason, description: target.Description) -> (ir.Module, Result, Error) {
	if allocator.procedure == nil {return nil, {}, .Invalid_Allocator}
	if description.architecture != "amd64" || description.operating_system != "windows" || description.abi != "msvc" || description.object_format != "coff" || description.pointer_bits != 64 || description.byte_order != .Little {return nil, {}, .Invalid_Target}
	if len(name) == 0 || len(callee_name) == 0 || name == callee_name || callee == 0 || (root != .Entry && root != .Export && root != .Dependency && root != .Entry_Export) {return nil, {}, .Invalid_Input}
	call, call_error := semantic.call_return_info(artifact, procedure)
	if call_error != .None || call.result_type != 0 {return nil, {}, .Unsupported}
	if call.callee != callee {return nil, {}, .Invalid_Input}
	for symbol in ([2]semantic.Symbol_ID{procedure, callee}) {
		cdecl, convention_error := semantic.published_proc_is_cdecl(artifact, symbol)
		if convention_error != .None || !cdecl {return nil, {}, .Unsupported}
		proc_type, proc_error := semantic.symbol_type(artifact, symbol)
		if proc_error != .None {return nil, {}, .Unsupported}
		count, param_error := semantic.proc_param_types(artifact, proc_type, nil)
		if param_error != .None || count != 0 {return nil, {}, .Unsupported}
	}
	module, module_error := ir.create_void_call(allocator, name, callee_name, root, .C, call.span)
	if module_error != .None {
		#partial switch module_error {
		case .Invalid_Allocator: return nil, {}, .Invalid_Allocator
		case .Invalid_Input: return nil, {}, .Invalid_Input
		case .Too_Large: return nil, {}, .Too_Large
		case .Allocation_Failed: return nil, {}, .Allocation_Failed
		case: return nil, {}, .Unsupported
		}
	}
	return module, Result{1}, .None
}
