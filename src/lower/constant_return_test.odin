package lower

import "core:testing"
import "core:mem"

import "../ir"
import "../semantic"
import "../target"

@(private="package")
test_target :: proc() -> target.Description {
	return target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
}

@(test)
constant_return_lowering_owns_ir_and_requires_published_c_signature :: proc(t: ^testing.T) {
	artifact, error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	root, _ := semantic.artifact_scope(artifact, 0, .Package)
	params, _ := semantic.artifact_scope(artifact, root, .Block)
	results, _ := semantic.artifact_scope(artifact, root, .Block)
	result_type, _ := semantic.artifact_integer(artifact, true, 32)
	_, _ = semantic.artifact_symbol(artifact, "result", results, .Variable, result_type, false, {})
	procedure_type, _ := semantic.artifact_proc(artifact, params, results, "c")
	procedure, _ := semantic.artifact_symbol(artifact, "f", root, .Procedure, procedure_type, false, {})
	constant, _ := semantic.artifact_constant_integer(artifact, 0, "-42")
	value := semantic.Constant_Return{procedure, result_type, constant, {1, 10, 13}}
	testing.expect_value(t, semantic.artifact_record_constant_return(artifact, value), semantic.Error.None)
	_, _, not_published := constant_i32_return(context.allocator, artifact, procedure, "f", .Export, test_target())
	testing.expect_value(t, not_published, Error.Unsupported)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
	wrong := test_target()
	wrong.abi = "sysv"
	_, _, invalid_target := constant_i32_return(context.allocator, artifact, procedure, "f", .Export, wrong)
	testing.expect_value(t, invalid_target, Error.Invalid_Target)
	_, _, invalid_root := constant_i32_return(context.allocator, artifact, procedure, "f", .Invalid, test_target())
	testing.expect_value(t, invalid_root, Error.Invalid_Input)
	_, _, allocation_error := constant_i32_return(mem.nil_allocator(), artifact, procedure, "f", .Export, test_target())
	testing.expect_value(t, allocation_error, Error.Allocation_Failed)
	module, result, lower_error := constant_i32_return(context.allocator, artifact, procedure, "external_f", .Export, test_target())
	semantic.destroy_artifact(&artifact)
	if !testing.expect_value(t, lower_error, Error.None) {return}
	defer ir.destroy_module(&module)
	info, info_error := ir.i32_return_info(module)
	testing.expect_value(t, info_error, ir.Error.None)
	testing.expect_value(t, info.entry, result.entry)
	testing.expect_value(t, info.constant, i32(-42))
	testing.expect_value(t, info.location, value.span)
	testing.expect_value(t, info.root, ir.Root_Reason.Export)
	name: [10]u8
	testing.expect_value(t, ir.copy_root_name(module, name[:]), ir.Error.None)
	testing.expect_value(t, string(name[:]), "external_f")
}

@(test)
constant_return_lowering_rejects_ineligible_functions :: proc(t: ^testing.T) {
	cases := [?]struct {convention: string, bits: u16, signed, parameter, record: bool, value: string}{
		{"odin", 32, true, false, true, "1"},
		{"c", 64, true, false, true, "1"},
		{"c", 32, false, false, true, "1"},
		{"c", 32, true, true, true, "1"},
		{"c", 32, true, false, false, "1"},
		{"c", 32, true, false, true, "2147483648"},
		{"c", 32, true, false, true, "-2147483649"},
	}
	for item in cases {
		artifact, error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, error, semantic.Error.None) {continue}
		root, _ := semantic.artifact_scope(artifact, 0, .Package)
		params, _ := semantic.artifact_scope(artifact, root, .Block)
		results, _ := semantic.artifact_scope(artifact, root, .Block)
		result_type, _ := semantic.artifact_integer(artifact, item.signed, item.bits)
		if item.parameter {_, _ = semantic.artifact_symbol(artifact, "p", params, .Variable, result_type, false, {})}
		_, _ = semantic.artifact_symbol(artifact, "result", results, .Variable, result_type, false, {})
		procedure_type, _ := semantic.artifact_proc(artifact, params, results, item.convention)
		procedure, _ := semantic.artifact_symbol(artifact, "f", root, .Procedure, procedure_type, false, {})
		constant, _ := semantic.artifact_constant_integer(artifact, 0, item.value)
		if item.record {testing.expect_value(t, semantic.artifact_record_constant_return(artifact, {procedure, result_type, constant, {1, 0, 1}}), semantic.Error.None)}
		testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
		module, result, lower_error := constant_i32_return(context.allocator, artifact, procedure, "f", .Export, test_target())
		testing.expect_value(t, lower_error, Error.Unsupported)
		testing.expect(t, module == nil && result.entry == 0)
		ir.destroy_module(&module)
		semantic.destroy_artifact(&artifact)
	}
}

@(test)
direct_call_lowering_preserves_the_checked_dependency :: proc(t: ^testing.T) {
	artifact, error := semantic.create_artifact(context.allocator)
	if !testing.expect_value(t, error, semantic.Error.None) {return}
	root, _ := semantic.artifact_scope(artifact, 0, .Package)
	params, _ := semantic.artifact_scope(artifact, root, .Block)
	results, _ := semantic.artifact_scope(artifact, root, .Block)
	result_type, _ := semantic.artifact_integer(artifact, true, 32)
	_, _ = semantic.artifact_symbol(artifact, "result", results, .Variable, result_type, false, {})
	procedure_type, _ := semantic.artifact_proc(artifact, params, results, "c")
	caller, _ := semantic.artifact_symbol(artifact, "f", root, .Procedure, procedure_type, false, {})
	callee, _ := semantic.artifact_symbol(artifact, "g", root, .Procedure, procedure_type, false, {})
	other, _ := semantic.artifact_symbol(artifact, "h", root, .Procedure, procedure_type, false, {})
	value := semantic.Call_Return{caller, callee, result_type, {1, 10, 13}}
	testing.expect_value(t, semantic.artifact_record_call_return(artifact, value), semantic.Error.None)
	_, _, not_published := direct_i32_call(context.allocator, artifact, caller, callee, "f", "g", .Export, test_target())
	testing.expect_value(t, not_published, Error.Unsupported)
	testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
	_, _, wrong_callee := direct_i32_call(context.allocator, artifact, caller, other, "f", "h", .Export, test_target())
	testing.expect_value(t, wrong_callee, Error.Invalid_Input)
	_, _, same_name := direct_i32_call(context.allocator, artifact, caller, callee, "f", "f", .Export, test_target())
	testing.expect_value(t, same_name, Error.Invalid_Input)
	_, _, allocation_error := direct_i32_call(mem.nil_allocator(), artifact, caller, callee, "f", "g", .Export, test_target())
	testing.expect_value(t, allocation_error, Error.Allocation_Failed)
	module, result, lower_error := direct_i32_call(context.allocator, artifact, caller, callee, "external_f", "external_g", .Export, test_target())
	semantic.destroy_artifact(&artifact)
	if !testing.expect_value(t, lower_error, Error.None) {return}
	defer ir.destroy_module(&module)
	info, info_error := ir.i32_call_info(module)
	testing.expect_value(t, info_error, ir.Error.None)
	testing.expect_value(t, info.entry, result.entry)
	testing.expect_value(t, info.location, value.span)
	name, dependency: [10]u8
	testing.expect_value(t, ir.copy_root_name(module, name[:]), ir.Error.None)
	testing.expect_value(t, ir.copy_callee_name(module, dependency[:]), ir.Error.None)
	testing.expect_value(t, string(name[:]), "external_f")
	testing.expect_value(t, string(dependency[:]), "external_g")
}

@(test)
empty_void_lowering_requires_published_zero_argument_c_procedure :: proc(t: ^testing.T) {
	cases := [?]struct {convention: string, parameter, record, lowerable: bool}{
		{"c", false, true, true},
		{"odin", false, true, false},
		{"c", true, true, false},
		{"c", false, false, false},
	}
	for item in cases {
		artifact, error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, error, semantic.Error.None) {continue}
		root, _ := semantic.artifact_scope(artifact, 0, .Package)
		params, _ := semantic.artifact_scope(artifact, root, .Block)
		results, _ := semantic.artifact_scope(artifact, root, .Block)
		integer, _ := semantic.artifact_integer(artifact, true, 32)
		if item.parameter {_, _ = semantic.artifact_symbol(artifact, "p", params, .Variable, integer, false, {})}
		proc_type, _ := semantic.artifact_proc(artifact, params, results, item.convention)
		procedure, _ := semantic.artifact_symbol(artifact, "quiet", root, .Procedure, proc_type, false, {})
		if item.record {testing.expect_value(t, semantic.artifact_record_empty_procedure(artifact, {procedure, {1, 2, 4}}), semantic.Error.None)}
		_, _, not_published := empty_void_return(context.allocator, artifact, procedure, "quiet", .Export, test_target())
		testing.expect_value(t, not_published, Error.Unsupported)
		testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
		if item.lowerable {
			wrong := test_target()
			wrong.abi = "sysv"
			_, _, wrong_target := empty_void_return(context.allocator, artifact, procedure, "quiet", .Export, wrong)
			testing.expect_value(t, wrong_target, Error.Invalid_Target)
			_, _, wrong_root := empty_void_return(context.allocator, artifact, procedure, "quiet", .Invalid, test_target())
			testing.expect_value(t, wrong_root, Error.Invalid_Input)
			_, _, allocation_error := empty_void_return(mem.nil_allocator(), artifact, procedure, "quiet", .Export, test_target())
			testing.expect_value(t, allocation_error, Error.Allocation_Failed)
		}
		module, result, lower_error := empty_void_return(context.allocator, artifact, procedure, "quiet", .Export, test_target())
		semantic.destroy_artifact(&artifact)
		if !item.lowerable {
			testing.expect_value(t, lower_error, Error.Unsupported)
			testing.expect(t, module == nil && result.entry == 0)
		} else if testing.expect_value(t, lower_error, Error.None) {
			info, info_error := ir.void_return_info(module)
			testing.expect_value(t, info_error, ir.Error.None)
			testing.expect_value(t, info.entry, result.entry)
			testing.expect(t, info.location.file == 1)
			testing.expect_value(t, info.root, ir.Root_Reason.Export)
		}
		ir.destroy_module(&module)
	}
}

@(test)
direct_void_call_lowering_keeps_dependency_and_requires_c_signatures :: proc(t: ^testing.T) {
	cases := [?]struct {caller_conv, callee_conv: string, caller_param, lowerable: bool}{
		{"c", "c", false, true},
		{"odin", "c", false, false},
		{"c", "odin", false, false},
		{"c", "c", true, false},
	}
	for item in cases {
		artifact, error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, error, semantic.Error.None) {continue}
		root, _ := semantic.artifact_scope(artifact, 0, .Package)
		caller_params, _ := semantic.artifact_scope(artifact, root, .Block)
		callee_params, _ := semantic.artifact_scope(artifact, root, .Block)
		results, _ := semantic.artifact_scope(artifact, root, .Block)
		integer, _ := semantic.artifact_integer(artifact, true, 32)
		if item.caller_param {_, _ = semantic.artifact_symbol(artifact, "x", caller_params, .Variable, integer, false, {})}
		caller_type, _ := semantic.artifact_proc(artifact, caller_params, results, item.caller_conv)
		callee_type, _ := semantic.artifact_proc(artifact, callee_params, results, item.callee_conv)
		caller, _ := semantic.artifact_symbol(artifact, "caller", root, .Procedure, caller_type, false, {})
		callee, _ := semantic.artifact_symbol(artifact, "callee", root, .Procedure, callee_type, false, {})
		call := semantic.Call_Return{caller, callee, 0, {1, 2, 5}}
		testing.expect_value(t, semantic.artifact_record_call_return(artifact, call), semantic.Error.None)
		_, _, unpublished := direct_void_call(context.allocator, artifact, caller, callee, "caller", "callee", .Export, test_target())
		testing.expect_value(t, unpublished, Error.Unsupported)
		testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
		module, result, lower_error := direct_void_call(context.allocator, artifact, caller, callee, "caller", "callee", .Export, test_target())
		semantic.destroy_artifact(&artifact)
		if !item.lowerable {
			testing.expect_value(t, lower_error, Error.Unsupported)
			testing.expect(t, module == nil && result.entry == 0)
		} else if testing.expect_value(t, lower_error, Error.None) {
			info, info_error := ir.void_call_info(module)
			testing.expect_value(t, info_error, ir.Error.None)
			testing.expect_value(t, info.entry, result.entry)
			testing.expect_value(t, info.location, call.span)
			name: [6]u8
			testing.expect_value(t, ir.copy_callee_name(module, name[:]), ir.Error.None)
			testing.expect_value(t, string(name[:]), "callee")
		}
		ir.destroy_module(&module)
	}
}
