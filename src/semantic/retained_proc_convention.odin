package semantic

import "../source"
import "../syntax"
import "../target"
import "../diagnostic"

@(private="package", require_results)
retained_proc_convention :: proc(written: string, description: target.Description) -> (string, Error) {
	convention := ""
	switch written {
	case "", "odin":
	case "c", "cdecl": convention = "cdecl"
	case "std", "stdcall": convention = "stdcall"
	case "fast", "fastcall": convention = "fastcall"
	case "contextless": convention = "contextless"
	case "none": convention = "none"
	case "naked": convention = "naked"
	case "win64": convention = "win64"
	case "sysv": convention = "sysv"
	case "preserve/none": convention = "preserve/none"
	case "preserve/most": convention = "preserve/most"
	case "preserve/all": convention = "preserve/all"
	case "system":
		if len(description.operating_system) == 0 {return "", .Invalid_Kind}
		convention = "stdcall" if description.operating_system == "windows" else "cdecl"
	case: return "", .Invalid_Value
	}
	switch convention {
	case "stdcall", "fastcall":
		if description.architecture != "i386" && description.architecture != "amd64" {return convention, .Invalid_Kind}
	case "win64", "sysv":
		if description.architecture != "amd64" {return convention, .Invalid_Kind}
	}
	return convention, .None
}

@(private="package", require_results)
retained_proc_written_convention :: proc(input: Retained_Check_Input, id: syntax.Node_ID, report: ^Uncovered_Report) -> (string, Error) {
	node, error := syntax.node(input.tree, id)
	view, view_error := source.view(input.snapshot)
	if error != .None || view_error != .None || node.kind != .Calling_Convention ||
	   node.span.end < node.span.start || node.span.end > u64(len(view.text)) ||
	   u64(node.tokens.end) != u64(node.tokens.start) + 1 {return "", .Invalid_Value}
	token, token_error := syntax.token(input.tree, node.tokens.start)
	if token_error != .None || token.span != node.span {return "", .Invalid_Value}
	spelling := view.text[int(node.span.start):int(node.span.end)]
	plain := token.kind == .String && len(spelling) >= 2 && spelling[0] == '"' && spelling[len(spelling) - 1] == '"'
	if plain {
		for byte in spelling[1:len(spelling) - 1] {
			if byte == '\\' {plain = false; break}
		}
	}
	decoded: []u8
	if plain {
		spelling = spelling[1:len(spelling) - 1]
	} else {
		buffer, count, decode_error := retained_string_node_decode(input, id, .Calling_Convention, report)
		if decode_error != .None {return "", decode_error}
		decoded = buffer
		spelling = string(decoded[:count])
	}
	defer delete(decoded, input.scratch)
	convention, convention_error := retained_proc_convention(spelling, input.description)
	if convention_error == .Invalid_Value || convention_error == .Invalid_Kind && convention == "" {
		uncovered := input
		uncovered.node = id
		return "", retained_uncovered_node(uncovered, report)
	}
	return convention, convention_error
}

@(private="package", require_results)
retained_proc_target_convention_diagnostic :: proc(input: Retained_Check_Input, procedure, params, results: syntax.Node_ID, convention: string, report: ^Uncovered_Report) -> Error {
	uncovered := input
	uncovered.node = procedure
	if input.diagnostics == nil || len(input.description.architecture) == 0 {return retained_uncovered_node(uncovered, report)}
	procedure_node, procedure_error := syntax.node(input.tree, procedure)
	last_node, last_error := syntax.node(input.tree, results if results != 0 else params)
	if procedure_error != .None || last_error != .None || procedure_node.span.file != last_node.span.file ||
	   last_node.span.end < procedure_node.span.start {return .Invalid_Value}
	expected := "expected amd64, got "
	if convention == "stdcall" || convention == "fastcall" {expected = "expected either i386 or amd64, got "}
	prefix := "Invalid procedure calling convention \""
	middle := "\" for target architecture, "
	architecture := input.description.architecture
	if len(convention) > max(int) - len(prefix) - len(middle) - len(expected) ||
	   len(architecture) > max(int) - len(prefix) - len(convention) - len(middle) - len(expected) {
		return .Too_Large
	}
	message := make([]u8, len(prefix) + len(convention) + len(middle) + len(expected) + len(architecture), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	length := copy(message, prefix)
	length += copy(message[length:], convention)
	length += copy(message[length:], middle)
	length += copy(message[length:], expected)
	length += copy(message[length:], architecture)
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM086", severity = .Error,
		primary = {procedure_node.span.file, procedure_node.span.start, last_node.span.end},
		message = string(message[:length]),
	})
}
