package driver

import "core:mem"

import "../semantic"
import "../ir"
import "../lower"
import "../codegen"
import "../machine"
import "../object"
import "../target"

Fragment_Binding :: struct {
	symbol: semantic.Symbol_ID,
	link_name: string,
	external: bool,
}

Fragment_Root :: struct {
	symbol: semantic.Symbol_ID,
	reason: ir.Root_Reason,
}

Fragment_Object :: struct {
	symbol: semantic.Symbol_ID,
	retained_by: semantic.Symbol_ID,
	artifact: object.Artifact,
}

Fragment_Error :: enum {
	None,
	Invalid_Input,
	Unsupported,
	Capacity,
	Too_Large,
	Allocation_Failed,
	Stage_Failure,
}

@(private="package", require_results)
fragment_find :: proc(bindings: []Fragment_Binding, symbol: semantic.Symbol_ID) -> (Fragment_Binding, bool) {
	for binding in bindings {if binding.symbol == symbol {return binding, true}}
	return {}, false
}

@(private="package", require_results)
fragment_lower_error :: proc(error: lower.Error) -> Fragment_Error {
	#partial switch error {
	case .Invalid_Allocator, .Invalid_Input: return .Invalid_Input
	case .Unsupported, .Invalid_Target: return .Unsupported
	case .Too_Large: return .Too_Large
	case .Allocation_Failed: return .Allocation_Failed
	}
	return .Stage_Failure
}

@(private="package", require_results)
fragment_emit :: proc(allocator: mem.Allocator, artifact: semantic.Artifact, binding, callee: Fragment_Binding, is_call, is_void: bool, reason: ir.Root_Reason, description: target.Description) -> (object.Artifact, Fragment_Error) {
	module: ir.Module
	lower_error: lower.Error
	if is_call && is_void {
		module, _, lower_error = lower.direct_void_call(allocator, artifact, binding.symbol, callee.symbol, binding.link_name, callee.link_name, reason, description)
	} else if is_call {
		module, _, lower_error = lower.direct_i32_call(allocator, artifact, binding.symbol, callee.symbol, binding.link_name, callee.link_name, reason, description)
	} else if is_void {
		module, _, lower_error = lower.empty_void_return(allocator, artifact, binding.symbol, binding.link_name, reason, description)
	} else {
		module, _, lower_error = lower.constant_i32_return(allocator, artifact, binding.symbol, binding.link_name, reason, description)
	}
	if lower_error != .None {return nil, fragment_lower_error(lower_error)}
	text: machine.Artifact
	code_error: codegen.Error
	if is_call && is_void {
		text, _, code_error = codegen.emit_void_call(allocator, description, module)
	} else if is_call {
		text, _, code_error = codegen.emit_i32_call(allocator, description, module)
	} else if is_void {
		text, _, code_error = codegen.emit_void_return(allocator, description, module)
	} else {
		text, _, code_error = codegen.emit_i32_return(allocator, description, module)
	}
	ir.destroy_module(&module)
	if code_error != .None {
		#partial switch code_error {
		case .Invalid_Allocator: return nil, .Invalid_Input
		case .Invalid_Target: return nil, .Unsupported
		case .Too_Large: return nil, .Too_Large
		case .Allocation_Failed: return nil, .Allocation_Failed
		}
		return nil, .Stage_Failure
	}
	result, object_error := object.create_coff(allocator, description, text)
	machine.destroy_artifact(&text)
	if object_error != .None {
		#partial switch object_error {
		case .Invalid_Allocator: return nil, .Invalid_Input
		case .Invalid_Target: return nil, .Unsupported
		case .Too_Large: return nil, .Too_Large
		case .Allocation_Failed: return nil, .Allocation_Failed
		}
		return nil, .Stage_Failure
	}
	return result, .None
}

@(require_results)
emit_reachable_fragments :: proc(allocator: mem.Allocator, artifact: semantic.Artifact, roots: []Fragment_Root, bindings: []Fragment_Binding, description: target.Description, out: []Fragment_Object) -> (count: int, error: Fragment_Error) {
	if allocator.procedure == nil || artifact == nil || len(roots) == 0 {return 0, .Invalid_Input}
	for item in out {if item.symbol != 0 || item.retained_by != 0 || item.artifact != nil {return 0, .Invalid_Input}}
	for binding, i in bindings {
		if binding.symbol == 0 || len(binding.link_name) == 0 {return 0, .Invalid_Input}
		for byte in binding.link_name {if byte == 0 {return 0, .Invalid_Input}}
		kind, kind_error := semantic.symbol_kind(artifact, binding.symbol)
		if kind_error != .None || kind != .Procedure {return 0, .Invalid_Input}
		for prior in bindings[:i] {if prior.symbol == binding.symbol || prior.link_name == binding.link_name {return 0, .Invalid_Input}}
	}
	for root, i in roots {
		if root.symbol == 0 || (root.reason != .Entry && root.reason != .Export) {return 0, .Invalid_Input}
		for prior in roots[:i] {if prior.symbol == root.symbol && prior.reason == root.reason {return 0, .Invalid_Input}}
		binding, found := fragment_find(bindings, root.symbol)
		if !found || binding.external {return 0, .Invalid_Input}
	}
	written := 0
	committed := false
	defer if !committed {
		for &item in out[:written] {object.destroy_artifact(&item.artifact); item = {}}
	}
	for root in roots {
		current := root.symbol
		parent: semantic.Symbol_ID
		for current != 0 {
			seen := false
			for item in out[:written] {if item.symbol == current {seen = true; break}}
			if seen {break}
			binding, bound := fragment_find(bindings, current)
			if !bound {return 0, .Invalid_Input}
			if binding.external {break}
			if written >= len(out) {return 0, .Capacity}
			reason := ir.Root_Reason.Dependency
			retained_by := parent
			for explicit in roots {
				if explicit.symbol == current {
					if reason == .Dependency {reason = explicit.reason} else {reason = .Entry_Export}
					retained_by = 0
				}
			}
			out[written] = {symbol = current, retained_by = retained_by}
			written += 1
			call, call_error := semantic.call_return_info(artifact, current)
			is_call := call_error == .None
			callee: Fragment_Binding
			if is_call {
				callee, bound = fragment_find(bindings, call.callee)
				if !bound {return 0, .Invalid_Input}
			} else if call_error != .Unresolved {return 0, .Invalid_Input}
			is_void := is_call && call.result_type == 0
			if !is_call {
				_, empty_error := semantic.empty_procedure_info(artifact, current)
				if empty_error == .None {is_void = true} else if empty_error != .Unresolved {return 0, .Invalid_Input}
			}
			made, emit_error := fragment_emit(allocator, artifact, binding, callee, is_call, is_void, reason, description)
			if emit_error != .None {return 0, emit_error}
			out[written - 1].artifact = made
			parent = current
			current = call.callee if is_call else 0
		}
	}
	committed = true
	return written, .None
}
