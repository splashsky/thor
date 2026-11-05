package semantic

import "../source"

Retention_Root_Reason :: enum {
	Invalid,
	Entry,
	Export,
	Initialization,
	Finalization,
	Foreign_Interface,
	Runtime_Support,
	Reflection,
	Address_Escape,
	Required,
}

Retention_Dependency_Reason :: enum {
	Invalid,
	Reference,
	Runtime_Support,
	Type_Info,
}

Retention_Root :: struct {
	symbol: Symbol_ID,
	type: Type_ID,
	reason: Retention_Root_Reason,
	span: source.Span,
}

Retention_Dependency :: struct {
	owner: Symbol_ID,
	symbol: Symbol_ID,
	type: Type_ID,
	reason: Retention_Dependency_Reason,
	span: source.Span,
}

@(private="package", require_results)
retention_span_valid :: proc "contextless" (span: source.Span) -> bool {
	return span.start <= span.end && (span.file != 0 || span.start == 0 && span.end == 0)
}

@(private="package", require_results)
retention_root_valid :: proc(data: ^Artifact_Data, root: Retention_Root) -> Error {
	if !retention_span_valid(root.span) {return .Invalid_Value}
	if root.symbol != 0 && root.type != 0 || root.symbol == 0 && root.type == 0 {return .Invalid_Value}
	if root.symbol != 0 && u64(root.symbol) > u64(len(data.symbols)) {return .Invalid_Symbol}
	if root.type != 0 && u64(root.type) > u64(len(data.types)) {return .Invalid_Type}
	#partial switch root.reason {
	case .Entry, .Export, .Initialization, .Finalization, .Foreign_Interface, .Runtime_Support, .Address_Escape, .Required:
		if root.symbol == 0 {return .Invalid_Value}
	case .Reflection:
	case:
		return .Invalid_Kind
	}
	return .None
}

@(private="package", require_results)
retention_dependency_valid :: proc(data: ^Artifact_Data, dependency: Retention_Dependency) -> Error {
	if !retention_span_valid(dependency.span) {return .Invalid_Value}
	if dependency.owner == 0 || u64(dependency.owner) > u64(len(data.symbols)) {return .Invalid_Symbol}
	if dependency.symbol != 0 && dependency.type != 0 ||
	   dependency.symbol == 0 && dependency.type == 0 {return .Invalid_Value}
	if dependency.symbol != 0 && u64(dependency.symbol) > u64(len(data.symbols)) {return .Invalid_Symbol}
	if dependency.type != 0 && u64(dependency.type) > u64(len(data.types)) {return .Invalid_Type}
	#partial switch dependency.reason {
	case .Reference, .Runtime_Support:
		if dependency.symbol == 0 {return .Invalid_Value}
	case .Type_Info:
		if dependency.type == 0 {return .Invalid_Value}
	case:
		return .Invalid_Kind
	}
	return .None
}

@(require_results)
artifact_record_retention_root :: proc(artifact: Artifact, root: Retention_Root) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if error = retention_root_valid(data, root); error != .None {return error}
	for prior in data.retention_roots {if prior == root {return .None}}
	if u64(len(data.retention_roots)) >= u64(max(u32)) {return .Too_Large}
	if data.retention_roots == nil {
		items, allocation_error := make([dynamic]Retention_Root, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.retention_roots = items
	}
	if reserve(&data.retention_roots, len(data.retention_roots) + 1) != nil {return .Allocation_Failed}
	append(&data.retention_roots, root)
	return .None
}

@(require_results)
artifact_record_retention_dependency :: proc(artifact: Artifact, dependency: Retention_Dependency) -> Error {
	data, error := artifact_writable(artifact)
	if error != .None {return error}
	if error = retention_dependency_valid(data, dependency); error != .None {return error}
	for prior in data.retention_dependencies {if prior == dependency {return .None}}
	if u64(len(data.retention_dependencies)) >= u64(max(u32)) {return .Too_Large}
	if data.retention_dependencies == nil {
		items, allocation_error := make([dynamic]Retention_Dependency, 0, 4, data.allocator)
		if allocation_error != nil || cap(items) < 4 {delete(items); return .Allocation_Failed}
		data.retention_dependencies = items
	}
	if reserve(&data.retention_dependencies, len(data.retention_dependencies) + 1) != nil {return .Allocation_Failed}
	append(&data.retention_dependencies, dependency)
	return .None
}

@(require_results)
retention_root_count :: proc(artifact: Artifact) -> (int, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	return len(data.retention_roots), .None
}

@(require_results)
retention_dependency_count :: proc(artifact: Artifact) -> (int, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return 0, error}
	return len(data.retention_dependencies), .None
}

@(require_results)
retention_root_at :: proc(artifact: Artifact, index: int) -> (Retention_Root, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if index < 0 || index >= len(data.retention_roots) {return {}, .Invalid_Value}
	return data.retention_roots[index], .None
}

@(require_results)
retention_dependency_at :: proc(artifact: Artifact, index: int) -> (Retention_Dependency, Error) {
	data, error := artifact_data(artifact)
	if error != .None {return {}, error}
	if index < 0 || index >= len(data.retention_dependencies) {return {}, .Invalid_Value}
	return data.retention_dependencies[index], .None
}

@(private="package", require_results)
validate_retention :: proc(data: ^Artifact_Data) -> Error {
	for root, i in data.retention_roots {
		if error := retention_root_valid(data, root); error != .None {return error}
		for prior in data.retention_roots[:i] {if prior == root {return .Invalid_Value}}
	}
	for dependency, i in data.retention_dependencies {
		if error := retention_dependency_valid(data, dependency); error != .None {return error}
		for prior in data.retention_dependencies[:i] {if prior == dependency {return .Invalid_Value}}
	}
	return .None
}
