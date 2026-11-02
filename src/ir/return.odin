package ir

import "core:mem"

import "../source"

Module :: distinct rawptr

Root_Reason :: enum {
	Invalid,
	Entry,
	Export,
	Dependency,
	Entry_Export,
}

Calling_Convention :: enum {
	Invalid,
	C,
}

Error :: enum {
	None,
	Invalid_Allocator,
	Invalid_Module,
	Invalid_Input,
	Too_Large,
	Allocation_Failed,
	Insufficient_Buffer,
}

I32_Return_Info :: struct {
	entry: Block_ID,
	value: Value_ID,
	constant: i32,
	location: source.Span,
	root: Root_Reason,
	convention: Calling_Convention,
	name_bytes: u32,
}

I32_Call_Info :: struct {
	entry: Block_ID,
	value: Value_ID,
	location: source.Span,
	root: Root_Reason,
	convention: Calling_Convention,
	name_bytes: u32,
	callee_bytes: u32,
}

Void_Return_Info :: struct {
	entry: Block_ID,
	location: source.Span,
	root: Root_Reason,
	convention: Calling_Convention,
	name_bytes: u32,
}

Void_Call_Info :: struct {
	entry: Block_ID,
	location: source.Span,
	root: Root_Reason,
	convention: Calling_Convention,
	name_bytes: u32,
	callee_bytes: u32,
}

@(private="package")
Return_Kind :: enum {I32_Return, I32_Call, Void_Return, Void_Call}

@(private="package")
Return_Data :: struct {
	allocator: mem.Allocator,
	kind: Return_Kind,
	info: I32_Return_Info,
	name: []u8,
	callee: []u8,
}

@(require_results)
create_i32_return :: proc(allocator: mem.Allocator, name: string, reason: Root_Reason, convention: Calling_Convention, value: i32, location: source.Span) -> (Module, Error) {
	if allocator.procedure == nil {return nil, .Invalid_Allocator}
	if len(name) == 0 || (reason != .Entry && reason != .Export && reason != .Dependency && reason != .Entry_Export) || convention != .C || location.file == 0 || location.start > location.end {return nil, .Invalid_Input}
	if u64(len(name)) > u64(max(u32)) - 5 {return nil, .Too_Large}
	for byte in name {if byte == 0 {return nil, .Invalid_Input}}
	data, data_error := new(Return_Data, allocator)
	if data_error != nil || data == nil {return nil, .Allocation_Failed}
	data.allocator = allocator
	module := Module(data)
	ok := false
	defer if !ok {destroy_module(&module)}
	name_copy, name_error := make([]u8, len(name), allocator)
	data.name = name_copy
	if name_error != nil || len(name_copy) != len(name) {return nil, .Allocation_Failed}
	copy(name_copy, name)
	data.info = {1, 1, value, location, reason, convention, u32(len(name))}
	data.kind = .I32_Return
	ok = true
	return module, .None
}

@(require_results)
create_i32_call :: proc(allocator: mem.Allocator, name, callee: string, reason: Root_Reason, convention: Calling_Convention, location: source.Span) -> (Module, Error) {
	if allocator.procedure == nil {return nil, .Invalid_Allocator}
	if len(name) == 0 || len(callee) == 0 || name == callee || (reason != .Entry && reason != .Export && reason != .Dependency && reason != .Entry_Export) || convention != .C || location.file == 0 || location.start > location.end {return nil, .Invalid_Input}
	if u64(len(name)) > u64(max(u32)) - 5 || u64(len(callee)) > u64(max(u32)) - 5 {return nil, .Too_Large}
	for byte in name {if byte == 0 {return nil, .Invalid_Input}}
	for byte in callee {if byte == 0 {return nil, .Invalid_Input}}
	data, data_error := new(Return_Data, allocator)
	if data_error != nil || data == nil {return nil, .Allocation_Failed}
	data.allocator = allocator
	module := Module(data)
	ok := false
	defer if !ok {destroy_module(&module)}
	data.name, data_error = make([]u8, len(name), allocator)
	if data_error != nil || len(data.name) != len(name) {return nil, .Allocation_Failed}
	data.callee, data_error = make([]u8, len(callee), allocator)
	if data_error != nil || len(data.callee) != len(callee) {return nil, .Allocation_Failed}
	copy(data.name, name)
	copy(data.callee, callee)
	data.info = {1, 1, 0, location, reason, convention, u32(len(name))}
	data.kind = .I32_Call
	ok = true
	return module, .None
}

@(require_results)
create_void_return :: proc(allocator: mem.Allocator, name: string, reason: Root_Reason, convention: Calling_Convention, location: source.Span) -> (Module, Error) {
	module, error := create_i32_return(allocator, name, reason, convention, 0, location)
	if error != .None {return nil, error}
	data := (^Return_Data)(module)
	data.kind = .Void_Return
	data.info.value = 0
	return module, .None
}

@(require_results)
create_void_call :: proc(allocator: mem.Allocator, name, callee: string, reason: Root_Reason, convention: Calling_Convention, location: source.Span) -> (Module, Error) {
	module, error := create_i32_call(allocator, name, callee, reason, convention, location)
	if error != .None {return nil, error}
	data := (^Return_Data)(module)
	data.kind = .Void_Call
	data.info.value = 0
	return module, .None
}

destroy_module :: proc(module: ^Module) {
	if module == nil || module^ == nil {return}
	data := (^Return_Data)(module^)
	allocator := data.allocator
	delete(data.name, allocator)
	delete(data.callee, allocator)
	free(data, allocator)
	module^ = nil
}

@(require_results)
i32_return_info :: proc(module: Module) -> (I32_Return_Info, Error) {
	if module == nil {return {}, .Invalid_Module}
	data := (^Return_Data)(module)
	if data.kind != .I32_Return {return {}, .Invalid_Module}
	return data.info, .None
}

@(require_results)
i32_call_info :: proc(module: Module) -> (I32_Call_Info, Error) {
	if module == nil {return {}, .Invalid_Module}
	data := (^Return_Data)(module)
	if data.kind != .I32_Call {return {}, .Invalid_Module}
	info := data.info
	return {info.entry, info.value, info.location, info.root, info.convention, info.name_bytes, u32(len(data.callee))}, .None
}

@(require_results)
void_return_info :: proc(module: Module) -> (Void_Return_Info, Error) {
	if module == nil {return {}, .Invalid_Module}
	data := (^Return_Data)(module)
	if data.kind != .Void_Return {return {}, .Invalid_Module}
	info := data.info
	return {info.entry, info.location, info.root, info.convention, info.name_bytes}, .None
}

@(require_results)
void_call_info :: proc(module: Module) -> (Void_Call_Info, Error) {
	if module == nil {return {}, .Invalid_Module}
	data := (^Return_Data)(module)
	if data.kind != .Void_Call {return {}, .Invalid_Module}
	info := data.info
	return {info.entry, info.location, info.root, info.convention, info.name_bytes, u32(len(data.callee))}, .None
}

@(require_results)
copy_root_name :: proc(module: Module, out: []u8) -> Error {
	if module == nil {return .Invalid_Module}
	data := (^Return_Data)(module)
	if len(out) < len(data.name) {return .Insufficient_Buffer}
	copy(out, data.name)
	return .None
}

@(require_results)
copy_callee_name :: proc(module: Module, out: []u8) -> Error {
	if module == nil {return .Invalid_Module}
	data := (^Return_Data)(module)
	if data.kind != .I32_Call && data.kind != .Void_Call {return .Invalid_Module}
	if len(out) < len(data.callee) {return .Insufficient_Buffer}
	copy(out, data.callee)
	return .None
}
