package semantic

import "../syntax"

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
			if checked.kind != .Bool {return retained_uncovered_node(input, report)}
			value = checked.boolean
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
