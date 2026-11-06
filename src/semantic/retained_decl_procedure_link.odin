package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package")
Retained_Procedure_Linkage :: enum {
	Default,
	Internal,
	Strong,
	Weak,
	Link_Once,
}

@(private="package")
Retained_Procedure_Link :: struct {
	symbol: Symbol_ID,
	signature: Type_ID,
	name, prefix, suffix: Exact_ID,
	linkage: Retained_Procedure_Linkage,
	required, exported: bool,
	seen_name, seen_prefix, seen_suffix, seen_linkage, seen_require, seen_export: bool,
}

@(private="package", require_results)
retained_procedure_link_attribute :: proc(input: Retained_Check_Input, name: syntax.Node_ID, single: bool, spelling: string, link: ^Retained_Procedure_Link, report: ^Uncovered_Report) -> Error {
	if link == nil {return retained_uncovered_node(input, report)}
	exact, present, value_error := retained_foreign_import_attribute_value(input, name, single, report)
	if value_error != .None {return value_error}
	data := (^Retained_Checker_Data)(input.checker)
	switch spelling {
	case "require", "export":
		seen := &link.seen_require if spelling == "require" else &link.seen_export
		if seen^ {return retained_uncovered_node(input, report)}
		seen^ = true
		value := true
		if present {
			checked := data.values[int(exact) - 1].value
			if checked.kind != .Bool {
				if checked.kind == .Invalid || spelling != "require" || input.diagnostics == nil {
					return retained_uncovered_node(input, report)
				}
				operator, operator_error := syntax.next_sibling(input.tree, name)
				if operator_error != .None || operator == 0 {return .Invalid_Value}
				expression, expression_error := syntax.next_sibling(input.tree, operator)
				if expression_error != .None || expression == 0 {return .Invalid_Value}
				expression_node, node_error := syntax.node(input.tree, expression)
				if node_error != .None {return .Invalid_Value}
				if expression_node.kind == .Value_Region {
					expression, expression_error = syntax.first_child(input.tree, expression)
					if expression_error != .None || expression == 0 {return .Invalid_Value}
					expression_node, node_error = syntax.node(input.tree, expression)
					if node_error != .None {return .Invalid_Value}
				}
				if diagnostic_error := retained_record_diagnostic(input.diagnostics, diagnostic.Message{
					code = "SEM070", severity = .Error, primary = expression_node.span,
					message = "Expected either a boolean or no parameter for 'require'",
				}); diagnostic_error != .None {return diagnostic_error}
				value = false
			} else {
				value = checked.boolean
			}
		}
		if spelling == "require" {link.required = value} else {link.exported = value}
	case "link_name", "link_prefix", "link_suffix", "linkage":
		seen := &link.seen_name
		if spelling == "link_prefix" {seen = &link.seen_prefix}
		if spelling == "link_suffix" {seen = &link.seen_suffix}
		if spelling == "linkage" {seen = &link.seen_linkage}
		if seen^ || !present {return retained_uncovered_node(input, report)}
		seen^ = true
		checked := data.values[int(exact) - 1].value
		if checked.kind != .String {return retained_uncovered_node(input, report)}
		if spelling == "linkage" {
			switch checked.string_value {
			case "internal": link.linkage = .Internal
			case "strong": link.linkage = .Strong
			case "weak": link.linkage = .Weak
			case "link_once": link.linkage = .Link_Once
			case: return retained_uncovered_node(input, report)
			}
		} else {
			valid, known := retained_foreign_link_text(checked.string_value, spelling != "link_name")
			if !known || !valid {return retained_uncovered_node(input, report)}
			switch spelling {
			case "link_name": link.name = exact
			case "link_prefix": link.prefix = exact
			case "link_suffix": link.suffix = exact
			}
		}
	case: return .Invalid_Kind
	}
	return .None
}

@(private="package", require_results)
retained_record_procedure_link :: proc(input: Retained_Check_Input, signature: Type_ID, link: Retained_Procedure_Link, report: ^Uncovered_Report) -> Error {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return artifact_error}
	if input.retention_owner == 0 || u64(input.retention_owner) > u64(len(artifact.symbols)) {return .Invalid_Symbol}
	if signature == 0 || u64(signature) > u64(len(artifact.types)) {return .Invalid_Type}
	owner := artifact.symbols[int(input.retention_owner) - 1]
	if owner.kind != .Procedure || owner.span.file == 0 {return .Invalid_Value}
	name, name_error := retained_foreign_link_string(data, link.name)
	prefix, prefix_error := retained_foreign_link_string(data, link.prefix)
	suffix, suffix_error := retained_foreign_link_string(data, link.suffix)
	if name_error != .None || prefix_error != .None || suffix_error != .None {return .Invalid_Value}
	if name != "" && (prefix != "" || suffix != "") {return retained_uncovered_node(input, report)}
	final_name := link.name
	if name == "" && (prefix != "" || suffix != "" || link.exported) {
		source_name := member_name(artifact, owner)
		if len(prefix) > max(int) - len(source_name) || len(suffix) > max(int) - len(prefix) - len(source_name) {
			return .Too_Large
		}
		buffer := make([]u8, len(prefix) + len(source_name) + len(suffix), input.scratch)
		if buffer == nil {return .Allocation_Failed}
		at := copy(buffer, prefix)
		at += copy(buffer[at:], source_name)
		at += copy(buffer[at:], suffix)
		final_name, name_error = retained_store_exact(data, 0, exact_string(string(buffer[:at])))
		delete(buffer, input.scratch)
		if name_error != .None {return name_error}
	}
	if link.required {
		if root_error := artifact_record_retention_root(data.artifact, {symbol = input.retention_owner, reason = .Required, span = owner.span}); root_error != .None {
			return root_error
		}
	}
	if link.exported {
		if root_error := artifact_record_retention_root(data.artifact, {symbol = input.retention_owner, reason = .Export, span = owner.span}); root_error != .None {
			return root_error
		}
	}
	if final_name == 0 && link.linkage == .Default && !link.required && !link.exported {return .None}
	for previous in data.procedure_links {
		if previous.symbol != input.retention_owner {continue}
		old_name, old_error := retained_foreign_link_string(data, previous.name)
		new_name, new_error := retained_foreign_link_string(data, final_name)
		if old_error != .None || new_error != .None {return .Invalid_Value}
		equal, equal_error := types_equal(data.artifact, previous.signature, signature)
		if equal_error != .None {return equal_error}
		if !equal || old_name != new_name || previous.linkage != link.linkage ||
		   previous.required != link.required || previous.exported != link.exported {return .Invalid_Value}
		return .None
	}
	if data.procedure_links == nil {
		entries, allocation_error := make([dynamic]Retained_Procedure_Link, 0, 4, data.allocator)
		if allocation_error != nil {delete(entries); return .Allocation_Failed}
		data.procedure_links = entries
	}
	if len(data.procedure_links) == max(int) {return .Too_Large}
	if reserve(&data.procedure_links, len(data.procedure_links) + 1) != nil {return .Allocation_Failed}
	stored := link
	stored.symbol, stored.signature, stored.name = input.retention_owner, signature, final_name
	append(&data.procedure_links, stored)
	return .None
}

@(private="package", require_results)
retained_link_integer :: proc "contextless" (kind: target.Basic_Kind) -> bool {
	#partial switch kind {
	case .I8, .U8, .Byte, .I16, .U16, .I32, .U32, .I64, .U64, .I128, .U128, .Rune, .Int, .Uint, .Uintptr,
	     .I16le, .U16le, .I32le, .U32le, .I64le, .U64le, .I128le, .U128le,
	     .I16be, .U16be, .I32be, .U32be, .I64be, .U64be, .I128be, .U128be:
		return true
	}
	return false
}

@(private="package", require_results)
retained_link_boolean :: proc "contextless" (kind: target.Basic_Kind) -> bool {
	return kind == .Bool || kind == .B8 || kind == .B16 || kind == .B32 || kind == .B64
}

@(private="package", require_results)
retained_link_parameter_similar :: proc(data: ^Artifact_Data, left, right: Type_ID, description: target.Description) -> (bool, Error) {
	artifact := Artifact(data)
	equal, equal_error := types_equal(artifact, left, right)
	if equal_error != .None || equal {return equal, equal_error}
	a, a_error := retained_underlying_type(artifact, left)
	b, b_error := retained_underlying_type(artifact, right)
	if a_error != .None {return false, a_error}
	if b_error != .None {return false, b_error}
	ai, bi := data.types[int(a) - 1], data.types[int(b) - 1]
	a_pointer := ai.kind == .Pointer || ai.kind == .Multi_Pointer || ai.kind == .Proc
	b_pointer := bi.kind == .Pointer || bi.kind == .Multi_Pointer || bi.kind == .Proc
	if a_pointer && b_pointer {return true, .None}
	a_basic, b_basic := retained_legacy_basic(ai), retained_legacy_basic(bi)
	a_integer, b_integer := retained_link_integer(a_basic), retained_link_integer(b_basic)
	if !((a_integer && (b_integer || retained_link_boolean(b_basic))) ||
	     (b_integer && retained_link_boolean(a_basic))) || !target.valid_description(description) {
		return false, .None
	}
	a_size := target.basic_layout(description, a_basic).size
	b_size := target.basic_layout(description, b_basic).size
	return a_size != 0 && a_size == b_size, .None
}

@(private="package", require_results)
retained_link_scope_similar :: proc(data: ^Artifact_Data, a, b: Scope_ID, description: target.Description) -> (bool, Error) {
	ai, bi := 0, 0
	for {
		for ai < len(data.symbols) && data.symbols[ai].scope != a {ai += 1}
		for bi < len(data.symbols) && data.symbols[bi].scope != b {bi += 1}
		if ai == len(data.symbols) || bi == len(data.symbols) {
			return ai == len(data.symbols) && bi == len(data.symbols), .None
		}
		left, right := data.symbols[ai], data.symbols[bi]
		if left.kind != .Variable || right.kind != .Variable {return false, .None}
		similar, error := retained_link_parameter_similar(data, left.type, right.type, description)
		if error != .None || !similar {return similar, error}
		ai += 1
		bi += 1
	}
}

@(private="package", require_results)
retained_link_foreign_similar :: proc(data: ^Artifact_Data, left, right: Type_ID, description: target.Description) -> (bool, Error) {
	artifact := Artifact(data)
	a, a_error := retained_underlying_type(artifact, left)
	b, b_error := retained_underlying_type(artifact, right)
	if a_error != .None {return false, a_error}
	if b_error != .None {return false, b_error}
	ai, bi := data.types[int(a) - 1], data.types[int(b) - 1]
	if ai.kind != .Proc || bi.kind != .Proc {
		return retained_link_parameter_similar(data, left, right, description)
	}
	if !ai.retained_proc || !bi.retained_proc ||
	   ai.retained_proc_variadic != bi.retained_proc_variadic ||
	   ai.retained_proc_c_vararg != bi.retained_proc_c_vararg ||
	   ai.retained_proc_variadic && ai.retained_proc_variadic_index != bi.retained_proc_variadic_index {
		return false, .None
	}
	params, params_error := retained_link_scope_similar(data, ai.params, bi.params, description)
	if params_error != .None || !params {return params, params_error}
	return retained_link_scope_similar(data, ai.results, bi.results, description)
}

@(private="package", require_results)
retained_unproven_program_link :: proc(checker: Retained_Checker, runtime_scope: Scope_ID, description: target.Description) -> (Symbol_ID, Error) {
	if checker == nil {return 0, .Invalid_Value}
	data := (^Retained_Checker_Data)(checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return 0, artifact_error}
	if runtime_scope == 0 || u64(runtime_scope) > u64(len(artifact.scopes)) ||
	   artifact.scopes[int(runtime_scope) - 1].kind != .Package {return 0, .Invalid_Scope}
	for link, index in data.procedure_links {
		if link.name == 0 {continue}
		name, name_error := retained_foreign_link_string(data, link.name)
		if name_error != .None {return 0, name_error}
		if name == "main" {
			if link.symbol == 0 || u64(link.symbol) > u64(len(artifact.symbols)) {return 0, .Invalid_Symbol}
			scope := artifact.symbols[int(link.symbol) - 1].scope
			if scope == 0 || u64(scope) > u64(len(artifact.scopes)) {return 0, .Invalid_Scope}
			in_runtime := scope == runtime_scope ||
			              artifact.scopes[int(scope) - 1].kind == .File &&
			              artifact.scopes[int(scope) - 1].parent == runtime_scope
			if !in_runtime {return link.symbol, .None}
			continue
		}
		for earlier in data.procedure_links[:index] {
			earlier_name, earlier_error := retained_foreign_link_string(data, earlier.name)
			if earlier_error != .None {return 0, earlier_error}
			if earlier.name != 0 && earlier_name == name && earlier.symbol != link.symbol {
				return link.symbol, .None
			}
		}
		for foreign_entity in data.resolved_entities {
			if !foreign_entity.is_foreign {continue}
			foreign_name, foreign_error := retained_foreign_link_string(data, foreign_entity.foreign_attributes.link_name)
			if foreign_error != .None {return 0, foreign_error}
			if foreign_name == name && foreign_entity.symbol != link.symbol {return link.symbol, .None}
		}
	}
	for foreign_entity, index in data.resolved_entities {
		if !foreign_entity.is_foreign {continue}
		name, name_error := retained_foreign_link_string(data, foreign_entity.foreign_attributes.link_name)
		if name_error != .None {return 0, name_error}
		if name == "" {return 0, .Invalid_Value}
		if name == "main" && foreign_entity.kind == .Procedure {return foreign_entity.symbol, .None}
		for earlier in data.resolved_entities[:index] {
			if !earlier.is_foreign || earlier.symbol == foreign_entity.symbol {continue}
			earlier_name, earlier_error := retained_foreign_link_string(data, earlier.foreign_attributes.link_name)
			if earlier_error != .None {return 0, earlier_error}
			if earlier_name != name {continue}
			similar, similar_error := retained_link_foreign_similar(artifact, earlier.type, foreign_entity.type, description)
			if similar_error != .None {return 0, similar_error}
			if !similar {return foreign_entity.symbol, .None}
		}
	}
	return 0, .None
}
