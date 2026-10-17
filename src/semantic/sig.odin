package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Procedure signature checking over resolved bindings (see
// signature-checking.md). Parameters and result bindings carry optional
// default values: bare identifiers may name anything but another
// parameter, while compound defaults must be constant. Every default
// converts toward its binding type with the call slice's shared rules,
// inferring the type when the binding leaves it out. Calling
// conventions are syntax-owned and never reach this checker.
// Construction failures return Errors; language violations report
// SEM017 into caller buffers. Successful signatures answer one type
// per binding, parameters then results, through types_out.

// One parameter or result binding. A zero type infers from the
// default; default_name carries the bare identifier text and is empty
// unless default_bare holds.
Signature_Binding :: struct {
	name:               string,
	type:               Type_ID,
	has_default:        bool,
	default:            Operand,
	default_span:       source.Span,
	default_name:       string,
	default_bare:       bool,
	default_bare_param: bool,
}

// Checks parameter and result bindings with defaults. Bindings
// without defaults echo their type; types_out holds parameters then
// results and must fit them all.
@(require_results)
check_signature :: proc(artifact: Artifact, params: []Signature_Binding, results: []Signature_Binding, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, types_out: []Type_ID) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(types_out) < len(params) + len(results) {
		return 0, .Too_Small
	}
	at := 0
	for binding in params {
		if binding_error := check_signature_binding(artifact, binding, description, scratch, &state, types_out[at:at + 1]); binding_error != .None {
			return state.diagnostics, binding_error
		}
		at += 1
	}
	for binding in results {
		if binding_error := check_signature_binding(artifact, binding, description, scratch, &state, types_out[at:at + 1]); binding_error != .None {
			return state.diagnostics, binding_error
		}
		at += 1
	}
	return drained(&state)
}

// Checks one binding's default, answering its resolved type. Errors
// reading the artifact abort the signature; anything else reports and
// continues with the next binding.
@(private="package", require_results)
check_signature_binding :: proc(artifact: Artifact, binding: Signature_Binding, description: target.Description, scratch: mem.Allocator, state: ^name_check_state, type_out: []Type_ID) -> Error {
	type_out[0] = binding.type
	if !binding.has_default {
		return .None
	}
	side, side_error := classify(artifact, binding.default, description)
	if side_error != .None {
		return side_error
	}
	if binding.default_bare && binding.default_bare_param {
		emit_default_param(state, binding.default_span)
		return .None
	}
	goal := binding.type
	if goal == 0 {
		inferred, inferred_error := infer_default_type(artifact, side)
		if inferred_error != .None {
			return inferred_error
		}
		goal = inferred
	}
	type_out[0] = goal
	if !binding.default_bare && side.constant == 0 {
		emit_default_const(state, binding.default_span, binding.name)
		return .None
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return data_error
	}
	conversion, conversion_error := convert_argument(artifact, data, goal, side, description, scratch)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return .None
	}
	spelling := target_spelling(artifact, goal, description)
	switch conversion.kind {
	case .Fits:
		return .None
	case .Truncates:
		emit_default_truncated(state, binding.default_span, conversion.shown, spelling)
		return .None
	case .Convert:
		emit_default_convert(state, binding.default_span, conversion.value, spelling, conversion.source)
		return .None
	case .Assign:
		emit_default_assign(state, binding.default_span, binding, side, spelling, scratch)
		return .None
	}
	return .None
}

// Quotes a bare default name for diagnostics.
@(private="package", require_results)
quote_default_name :: proc(name: string, scratch: mem.Allocator) -> (string, bool) {
	out := make([]u8, len(name) + 2, scratch)
	if out == nil {
		return "", false
	}
	out[0] = '\''
	copy(out[1:], name)
	out[len(out) - 1] = '\''
	return string(out), true
}

// SEM017 emitters: signature violations.
@(private="package")
emit_default_param :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Default parameter cannot be another parameter.", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Do not name another parameter in a default value."})
}

@(private="package")
emit_default_const :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Default parameter '", name, "' must be a constant.")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Use a compile-time known constant."})
}

@(private="package")
emit_default_assign :: proc(state: ^name_check_state, span: source.Span, binding: Signature_Binding, side: Side, spelling: string, scratch: mem.Allocator) {
	shown := binding.default_name
	if shown == "" {
		rendered, rendered_ok := cast_value(side, scratch)
		if !rendered_ok {
			state.exhausted = true
			return
		}
		shown = rendered
	} else {
		quoted, quoted_ok := quote_default_name(shown, scratch)
		if !quoted_ok {
			state.exhausted = true
			return
		}
		shown = quoted
	}
	message, message_ok := compose_default_assign(state, shown, domain_name(side), spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Convert the default to the binding type explicitly."})
}

@(private="package", require_results)
compose_default_assign :: proc(state: ^name_check_state, value, source, spelling: string) -> (string, bool) {
	before := "Cannot assign value "
	middle := " of type '"
	between := "' to '"
	after := "' in parameter value."
	need := len(before) + len(value) + len(middle) + len(source) + len(between) + len(spelling) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], value)
	at += len(value)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_default_convert :: proc(state: ^name_check_state, span: source.Span, value, spelling, source: string) {
	message, message_ok := compose_convert_arg(state, value, spelling, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Convert the default to the binding type explicitly."})
}

@(private="package")
emit_default_truncated :: proc(state: ^name_check_state, span: source.Span, shown, spelling: string) {
	message, message_ok := compose_truncated_arg(state, shown, spelling)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Provide a whole default for the binding type."})
}
