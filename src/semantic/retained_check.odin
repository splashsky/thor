package semantic

import "../source"
import "../syntax"
import "../target"
import "core:mem"

Retained_Source_Location_Policy :: enum {
	Unknown,
	Normal,
	Filename,
	None,
	Obfuscated,
}

Retained_Source_Location_File :: struct {
	file: source.File_ID,
	path: string,
}

@(private="package")
Retained_Control_Flow :: distinct rawptr
Retained_File_Read_Mode :: enum {Exists, Contents}

Retained_File_Read_Status :: enum {Unknown, Found, Not_Found, Permission, Too_Small}

Retained_File_Read_Result :: struct {
	status: Retained_File_Read_Status,
	content_count: int,
	path_count: int,
}

Retained_File_Reader :: struct {
	user_data: rawptr,
	read: proc(user_data: rawptr, file: source.File_ID, path: string, mode: Retained_File_Read_Mode, contents, resolved_path: []u8) -> (Retained_File_Read_Result, Error),
}

Retained_Checking_Policy :: struct {
	no_bounds_check: bool,
	no_type_assert: bool,
}

Retained_Panic_Policy :: enum {Unknown, Report, Ignore}

Retained_Package_Inventory :: struct {
	selected_graph_complete: bool,
	names: []string,
}

Retained_Polymorphic_Binding :: struct {
	name: string,
	value: Retained_Operand,
}

Retained_Check_Input :: struct {
	checker: Retained_Checker,
	tree: syntax.Tree,
	scope: Scope_ID,
	node: syntax.Node_ID,
	snapshot: source.Snapshot,
	description: target.Description,
	options: Check_Options,
	expected_type: Type_ID,
	type_only_operand: syntax.Node_ID,
	diagnostics: ^Retained_Diagnostic_Sink,
	number_reader: Number_Literal_Reader,
	text_reader: Text_Literal_Reader,
	scratch: mem.Allocator,
	declaration_files: []Retained_Declaration_File,
	retention_owner: Symbol_ID,
	enclosing_procedure: Type_ID,
	signature_scope: Scope_ID,
	runtime_scope: Scope_ID,
	entry_point_known: bool,
	entry_point: Symbol_ID,
	context_availability: Retained_Context_Availability,
	foreign_syntax: bool,
	foreign_proc_declaration: syntax.Node_ID,
	foreign_default_convention: string,
	named_enum_owner: Type_ID,
	named_enum_root: syntax.Node_ID,
	source_location_policy: Retained_Source_Location_Policy,
	source_location_files: []Retained_Source_Location_File,
	typeid_source_paths_proven: bool,
	target_features_proven: bool,
	target_feature_mode: Retained_Target_Feature_Mode,
	foreign_import_paths: []Retained_Foreign_Import_Path,
	conditional_lookup_guard: bool,
	conditional_epoch: u64,
	conditional_sources: rawptr,
	control_flow: Retained_Control_Flow,
	lexical_body: Retained_Lexical_Body,
	file_reader: Retained_File_Reader,
	checking_policy: Retained_Checking_Policy,
	dynamic_map_calls: bool,
	package_inventory: Retained_Package_Inventory,
	panic_policy: Retained_Panic_Policy,
	conditional_call_tree: syntax.Tree,
	conditional_call_root: syntax.Node_ID,
	polymorphic_bindings: []Retained_Polymorphic_Binding,
	sqrt_negative_nan_bits: u64,
	sqrt_quiets_nan_preserving_bits: bool,
}

Builtin_Uncovered :: struct {
	id: Builtin_ID,
	count: u64,
	first: source.Span,
}

Retained_Uncovered_Origin :: struct {
	file, procedure: string,
	line: i32,
}

Uncovered_Report :: struct {
	node_counts: [int(syntax.Kind.Invalid) + 1]u64,
	node_first: [int(syntax.Kind.Invalid) + 1]source.Span,
	node_total: u64,
	builtins: []Builtin_Uncovered,
	builtin_count: int,
	builtin_total: u64,
	first_kind: syntax.Kind,
	first: source.Span,
	first_builtin: Builtin_ID,
	first_is_builtin: bool,
	capture_origin: bool,
	first_origin: Retained_Uncovered_Origin,
}

@(private="package", require_results)
retained_lookup_checked :: proc(input: Retained_Check_Input, name: string, report: ^Uncovered_Report) -> (Symbol_ID, Error) {
	if input.checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	if input.conditional_lookup_guard && input.conditional_sources != nil {
		if error := retained_program_when_force(input, name, report); error != .None {return 0, error}
	}
	symbol, error := lookup_name(data.artifact, input.scope, name)
	if error != .None && error != .Unresolved {return 0, error}
	if error == .None && data.program_obligations_enabled && input.node != 0 && symbol != 0 {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return 0, artifact_error}
		if u64(symbol) > u64(len(artifact.symbols)) {return 0, .Invalid_Symbol}
		entry := artifact.symbols[int(symbol) - 1]
		if entry.scope == 0 || u64(entry.scope) > u64(len(artifact.scopes)) {return 0, .Invalid_Scope}
		scope_kind := artifact.scopes[int(entry.scope) - 1].kind
		if scope_kind == .Block || scope_kind == .Procedure {
			site, site_error := syntax.node(input.tree, input.node)
			if site_error != .None {return 0, .Invalid_Value}
			if entry.span.file == site.span.file && entry.span.start > site.span.start {
				for parent := site.parent; parent != 0; {
					ancestor, ancestor_error := syntax.node(input.tree, parent)
					if ancestor_error != .None {return 0, .Invalid_Value}
					if ancestor.kind == .Procedure_Expression {break}
					if ancestor.kind == .Defer_Statement {
						if entry.span.file == ancestor.span.file && entry.span.start > ancestor.span.start {
							if obligation_error := retained_program_record_obligation(input.checker, "Deferred_Forward_Name", site.span, site.kind); obligation_error != .None {
								return 0, obligation_error
							}
						}
						break
					}
					parent = ancestor.parent
				}
			}
		}
	}
	lexical := false
	if error == .None && input.lexical_body != nil {
		artifact, artifact_error := artifact_data(data.artifact)
		if artifact_error != .None {return 0, artifact_error}
		if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return 0, .Invalid_Symbol}
		body := (^Retained_Lexical_Body_Data)(input.lexical_body)
		owner := artifact.symbols[int(symbol) - 1].scope
		for scope := input.scope; scope != 0; {
			if u64(scope) > u64(len(artifact.scopes)) {return 0, .Invalid_Scope}
			if scope == owner {lexical = true; break}
			if scope == body.procedure_scope {
				if body.parent == nil {
					if owner == body.polymorphic_scope && owner != 0 {lexical = true}
					break
				}
				body = (^Retained_Lexical_Body_Data)(body.parent)
			}
			scope = artifact.scopes[int(scope) - 1].parent
		}
	}
	if input.conditional_lookup_guard && !lexical {
		if report == nil {return 0, .Invalid_Value}
		if guard_error := retained_when_guard_lookup(input, name, symbol, report); guard_error != .None {
			return 0, guard_error
		}
		if error == .None {
			artifact, artifact_error := artifact_data(data.artifact)
			if artifact_error != .None {return 0, artifact_error}
			if symbol == 0 || u64(symbol) > u64(len(artifact.symbols)) {return 0, .Invalid_Symbol}
			if artifact.symbols[int(symbol) - 1].kind != .Import_Name {
				symbol = retained_universe_declaration(data, symbol)
				if deprecated_error := retained_deprecated_use(input, symbol, report); deprecated_error != .None {return 0, deprecated_error}
				return symbol, .None
			}
		}
	}
	symbol = retained_universe_declaration(data, symbol)
	if error == .None {
		if deprecated_error := retained_deprecated_use(input, symbol, report); deprecated_error != .None {return 0, deprecated_error}
	}
	return symbol, error
}

@(private="package", require_results)
retained_check_node :: proc(input: Retained_Check_Input, report: ^Uncovered_Report) -> (syntax.Node, Error) {
	if input.checker == nil || report == nil {return {}, .Invalid_Value}
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return {}, artifact_error}
	if input.scope == 0 || u64(input.scope) > u64(len(artifact.scopes)) {return {}, .Invalid_Scope}
	if input.retention_owner != 0 && u64(input.retention_owner) > u64(len(artifact.symbols)) {return {}, .Invalid_Symbol}
	if input.expected_type != 0 && u64(input.expected_type) > u64(len(artifact.types)) {return {}, .Invalid_Type}
	if (input.named_enum_owner == 0) != (input.named_enum_root == 0) {return {}, .Invalid_Value}
	if input.named_enum_owner != 0 {
		if u64(input.named_enum_owner) > u64(len(artifact.types)) ||
		   !is_reserved_named(artifact, input.named_enum_owner) ||
		   artifact.types[int(input.named_enum_owner) - 1].elem_a != 0 {return {}, .Invalid_Type}
		enum_node, enum_error := syntax.node(input.tree, input.named_enum_root)
		if enum_error != .None || enum_node.kind != .Enum_Type {return {}, .Invalid_Value}
	}
	if !input.foreign_syntax && (input.foreign_proc_declaration != 0 || len(input.foreign_default_convention) != 0) {
		return {}, .Invalid_Value
	}
	if input.foreign_proc_declaration == 0 && len(input.foreign_default_convention) != 0 {return {}, .Invalid_Value}
	if input.foreign_proc_declaration != 0 {
		foreign_node, foreign_error := syntax.node(input.tree, input.foreign_proc_declaration)
		if foreign_error != .None || foreign_node.kind != .Procedure_Type {return {}, .Invalid_Value}
	}
	if input.enclosing_procedure != 0 {
		if u64(input.enclosing_procedure) > u64(len(artifact.types)) {return {}, .Invalid_Type}
		signature := artifact.types[int(input.enclosing_procedure) - 1]
		if signature.kind != .Proc || !signature.retained_proc {return {}, .Invalid_Type}
	}
	if input.scratch.procedure == nil {return {}, .Invalid_Allocator}
	view, source_error := source.view(input.snapshot)
	root, root_error := syntax.node(input.tree, 1)
	if source_error != .None || root_error != .None || root.kind != .File ||
	   root.span.file != view.file || root.span.start != 0 || root.span.end != u64(len(view.text)) {
		return {}, .Invalid_Value
	}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return {}, .Invalid_Value}
	return node, .None
}

@(private="package", require_results)
retained_uncovered_node :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, origin := #caller_location) -> Error {
	node, error := retained_check_node(input, report)
	if error != .None {return error}
	index := int(node.kind)
	if index < 0 || index >= len(report.node_counts) {return .Invalid_Value}
	if report.node_total == max(u64) || report.node_counts[index] == max(u64) {return .Too_Large}
	if report.node_total == 0 && report.builtin_total == 0 {
		report.first_kind = node.kind
		report.first = node.span
		if report.capture_origin {report.first_origin = {origin.file_path, origin.procedure, origin.line}}
	}
	if report.node_counts[index] == 0 {report.node_first[index] = node.span}
	report.node_counts[index] += 1
	report.node_total += 1
	return .Uncovered_Construct
}

@(private="package", require_results)
retained_uncovered_builtin :: proc(input: Retained_Check_Input, id: Builtin_ID, report: ^Uncovered_Report, origin := #caller_location) -> Error {
	node, error := retained_check_node(input, report)
	if error != .None {return error}
	if id == 0 || report.builtin_count < 0 || report.builtin_count > len(report.builtins) {return .Invalid_Value}
	if report.builtin_total == max(u64) {return .Too_Large}
	for &entry in report.builtins[:report.builtin_count] {
		if entry.id != id {continue}
		if entry.count == max(u64) {return .Too_Large}
		entry.count += 1
		report.builtin_total += 1
		return .Uncovered_Construct
	}
	if report.builtin_count == len(report.builtins) {return .Exhausted}
	if report.node_total == 0 && report.builtin_total == 0 {
		report.first_kind = node.kind
		report.first = node.span
		report.first_builtin = id
		report.first_is_builtin = true
		if report.capture_origin {report.first_origin = {origin.file_path, origin.procedure, origin.line}}
	}
	report.builtins[report.builtin_count] = {id, 1, node.span}
	report.builtin_count += 1
	report.builtin_total += 1
	return .Uncovered_Construct
}
