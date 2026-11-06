package semantic

import "../diagnostic"
import "../syntax"
import "../target"

@(private="package", require_results)
retained_call_features_text :: proc(artifact: ^Artifact_Data, procedure: Type_ID) -> (required, enabled: string, error: Error) {
	for features in artifact.proc_target_features {
		if features.procedure != procedure {continue}
		if u64(features.required_off) + u64(features.required_len) > u64(len(artifact.pool)) ||
		   u64(features.enabled_off) + u64(features.enabled_len) > u64(len(artifact.pool)) {
			return "", "", .Dangling_Reference
		}
		return pool_text(artifact, features.required_off, features.required_len),
		       pool_text(artifact, features.enabled_off, features.enabled_len), .None
	}
	return "", "", .None
}

@(private="package", require_results)
retained_call_feature_finding :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, span: syntax.Node, prefix, detail, suffix: string, suggestion: bool) -> Error {
	if input.diagnostics == nil {return retained_uncovered_node(input, report)}
	display := detail
	for byte, i in detail {if byte == 0 {display = detail[:i]; break}}
	note_prefix, note_suffix := "\tSuggested Example: @(enable_target_feature=\"", "\")"
	if len(display) > (max(int) - len(prefix) - len(suffix) - len(note_prefix) - len(note_suffix)) / 2 {
		return .Too_Large
	}
	message := make([]u8, len(prefix) + len(display) + len(suffix), input.scratch)
	if message == nil {return .Allocation_Failed}
	defer delete(message, input.scratch)
	at := copy(message, prefix)
	at += copy(message[at:], display)
	at += copy(message[at:], suffix)
	notes: [1]string
	note: []u8
	defer if note != nil {delete(note, input.scratch)}
	if suggestion {
		note = make([]u8, len(note_prefix) + len(display) + len(note_suffix), input.scratch)
		if note == nil {return .Allocation_Failed}
		at_note := copy(note, note_prefix)
		at_note += copy(note[at_note:], display)
		at_note += copy(note[at_note:], note_suffix)
		notes[0] = string(note[:at_note])
	}
	note_count := 1 if suggestion else 0
	return retained_record_diagnostic(input.diagnostics, diagnostic.Message{
		code = "SEM010", severity = .Error, primary = span.span,
		message = string(message[:at]), notes = notes[:note_count],
	})
}

@(private="package", require_results)
retained_call_target_features :: proc(input: Retained_Check_Input, report: ^Uncovered_Report, callee: Retained_Operand, policy: Retained_Procedure_Inline_Policy, generic: bool) -> (bool, Error) {
	data := (^Retained_Checker_Data)(input.checker)
	artifact, artifact_error := artifact_data(data.artifact)
	if artifact_error != .None {return false, artifact_error}
	base, base_error := retained_underlying_type(data.artifact, callee.type)
	if base_error != .None {return false, base_error}
	required, enabled, feature_error := retained_call_features_text(artifact, base)
	if feature_error != .None {return false, feature_error}
	if required == "" && enabled == "" {return false, .None}
	if !input.target_features_proven {return false, retained_uncovered_node(input, report)}
	if !target.valid_description(input.description) {return false, .Invalid_Value}
	node, node_error := syntax.node(input.tree, input.node)
	if node_error != .None {return false, .Invalid_Value}
	reported := false
	if required != "" {
		valid, invalid := target.target_feature_valid_for_target(input.description, required)
		prefix, suffix := "Called procedure requires target feature '", "' which is invalid for the build target"
		if valid {
			valid, invalid = target.target_feature_enabled_detail(input.description, required)
			prefix, suffix = "Calling this procedure requires target feature '", "' to be enabled"
		}
		if !valid {
			if error := retained_call_feature_finding(input, report, node, prefix, invalid, suffix, false); error != .None {return false, error}
			reported = true
		}
	}
	if enabled != "" {
		valid, invalid := target.target_feature_valid_for_target(input.description, enabled)
		if !valid {
			if error := retained_call_feature_finding(input, report, node, "Called procedure enables target feature '", invalid, "' which is invalid for the build target", false); error != .None {return false, error}
			reported = true
		}
		inlined := policy == .Force_Inline
		if policy == .Default && callee.symbol != 0 {
			kind, kind_error := symbol_kind(data.artifact, callee.symbol)
			if kind_error != .None {return false, kind_error}
			if kind == .Procedure {
				entry, found, entry_error := retained_generic_declaration(data, callee.symbol)
				if entry_error != .None {return false, entry_error}
				if !found || !generic && entry.state != .Resolved {return false, retained_uncovered_node(input, report)}
				for inline in data.inline_policies {
					if inline.symbol == callee.symbol {inlined = inline.policy == .Force_Inline; break}
				}
			}
		}
		if inlined {
			if input.enclosing_procedure == 0 {
				if error := retained_call_feature_finding(input, report, node, "Calling a '#force_inline' procedure that enables target features is not allowed at file scope", "", "", false); error != .None {return false, error}
				reported = true
			} else {
				caller, caller_error := retained_underlying_type(data.artifact, input.enclosing_procedure)
				if caller_error != .None {return false, caller_error}
				_, caller_enabled, caller_feature_error := retained_call_features_text(artifact, caller)
				if caller_feature_error != .None {return false, caller_feature_error}
				contains, missing := target.target_feature_contains_all(caller_enabled, enabled)
				if !contains {
					if error := retained_call_feature_finding(input, report, node, "Inlined procedure enables target feature '", missing, "', this requires the calling procedure to at least enable the same feature", true); error != .None {return false, error}
					reported = true
				}
			}
		}
	}
	return reported, .None
}
