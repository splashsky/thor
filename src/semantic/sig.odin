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
// unless default_bare holds. default_addressable is true only when the caller
// has proven the bare default name denotes an addressable value. A nil
// default carries no operand and converts as untyped nil instead.
Signature_Binding :: struct {
	name:               string,
	type:               Type_ID,
	type_spelling:      string,
	has_default:        bool,
	default:            Operand,
	default_nil:        bool,
	default_span:       source.Span,
	default_name:       string,
	default_bare:       bool,
	default_bare_param: bool,
	default_addressable: bool,
	default_spelling:   string,
	default_folded:     string,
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

// Reports a value assigned to a parameter whose type is already invalid.
@(require_results)
check_invalid_parameter_default :: proc(artifact: Artifact, value: Operand, untyped_nil: bool, span: source.Span, spelling: string, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	_, artifact_error := artifact_data(artifact)
	if artifact_error != .None {return 0, artifact_error}
	side := Side{class = .Untyped_Nil}
	if !untyped_nil {
		classified, err := classify(artifact, value, description)
		if err != .None {return 0, err}
		side = classified
	}
	emit_default_assign(&state, span, spelling, assign_source_name(artifact, side, description, scratch), "invalid type", "", scratch)
	return drained(&state)
}

// Reports a bare default reference to another parameter.
@(require_results)
check_parameter_default_reference :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_default_param(&state, span)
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
	side: Side
	if binding.default_nil {
		side = Side{class = .Untyped_Nil, text = binding.default_spelling, has_text = len(binding.default_spelling) > 0}
	} else {
		classified, side_error := classify(artifact, binding.default, description)
		if side_error != .None {
			return side_error
		}
		side = classified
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
	spelling := type_spelling_or(binding.type_spelling, artifact, goal, description)
	if conversion.kind != .Fits && ((side.class == .Untyped_Bool && side.type == 0) || (side.boolean_result && side.constant != 0)) {
		base, base_ok := unwrap_distinct(artifact, goal)
		if base_ok {
			info, info_error := type_info(artifact, base)
			if info_error == .None && info.kind == .Array {
				leaf, leaf_ok := array_leaf_type(artifact, goal)
				if leaf_ok && is_integer_goal(artifact, leaf) {
					leaf_spelling := assign_goal_spelling(artifact, leaf, "", description, scratch)
					emit_default_untyped(state, binding.default_span, binding.default_spelling, leaf_spelling, "untyped bool", "")
					return .None
				}
			}
		}
	}
	switch conversion.kind {
	case .Fits:
		if binding.default_bare && binding.default_bare_param {
			emit_default_param(state, binding.default_span)
		} else if !binding.default_bare && !binding.default_nil && !binding.default.known_nil && side.constant == 0 {
			emit_default_const(state, binding.default_span, binding.default_spelling)
		}
		return .None
	case .Truncates:
		emit_default_truncated(state, binding.default_span, binding.default_spelling, spelling, conversion.shown)
		return .None
	case .Convert:
		if side.boolean_result && side.constant == 0 {
			emit_default_untyped(state, binding.default_span, binding.default_spelling, spelling, "untyped bool", "")
			return .None
		}
		if side.boolean_result && side.constant != 0 && side.has_text && side.text == "false" && is_integer_goal(artifact, goal) {
			emit_default_untyped(state, binding.default_span, binding.default_spelling, spelling, "untyped bool", "{}")
			return .None
		}
		if goal_is_enum(artifact, goal) {
			emit_default_enum(state, binding.default_span, binding.default_spelling, spelling, conversion.source)
			return .None
		}
		if signed, bits, int_ok := int_goal_bits(artifact, goal); int_ok && side.class == .Untyped_Int {
			emit_default_numeric(state, binding.default_span, binding.default_spelling, binding.default_folded, spelling, signed, bits, scratch)
			return .None
		}
		if (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) && or_else_nil_hint_goal(artifact, goal) {
			emit_default_untyped(state, binding.default_span, binding.default_spelling, spelling, conversion.source, "nil")
			return .None
		}
		if side.type == 0 && side.constant != 0 && (goal_takes_untyped_head(artifact, goal) || or_else_nil_hint_goal(artifact, goal)) {
			suggestion := ""
			if side.class == .Untyped_Bool && side.text == "false" && is_integer_goal(artifact, goal) {suggestion = "{}"}
			emit_default_untyped(state, binding.default_span, binding.default_spelling, spelling, conversion.source, suggestion)
			return .None
		}
		zero_suggestion := ""
		if (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) {
			base, base_ok := unwrap_distinct(artifact, goal)
			if base_ok {
				info, info_error := type_info(artifact, base)
				if info_error == .None {
					#partial switch info.kind {
					case .Raw_Pointer: zero_suggestion = "nil"
					case .String, .CString: zero_suggestion = "\"\""
					}
				}
			}
		}
		emit_default_convert(state, binding.default_span, binding.default_spelling, spelling, conversion.source, fold_or_spelling(binding.default_folded, binding.default_spelling), untyped_zero_boolean_goal(artifact, goal, side), zero_suggestion)
		return .None
	case .Close:
		if (side.class == .Untyped_Bool || (side.boolean_result && side.constant != 0)) && side.text == "false" && is_integer_goal(artifact, goal) {
			emit_default_untyped(state, binding.default_span, binding.default_spelling, spelling, conversion.source, "{}")
		} else {
			emit_default_enum(state, binding.default_span, binding.default_spelling, spelling, conversion.source)
		}
		return .None
	case .Assign:
		note := ""
		if binding.default_bare {
			note_ok := true
			if !binding.default_bare_param {
				hint_goal := goal
				if base, base_ok := unwrap_distinct(artifact, goal); base_ok {hint_goal = base}
				note, note_ok = pointer_hint_note(artifact, hint_goal, side, binding.default_spelling, binding.default_addressable, state)
			}
			hint_side := side
			if base, base_ok := unwrap_distinct(artifact, side.type); base_ok {hint_side.type = base}
			if note_ok && len(note) == 0 {note, note_ok = pointer_strip_note(artifact, goal, hint_side, binding.default_spelling, state)}
			if note_ok && len(note) == 0 {note, note_ok = assign_cast_note(artifact, goal, side.type, state, spelling)}
			if !note_ok {state.exhausted = true; return .None}
		}
		emit_default_assign(state, binding.default_span, binding.default_spelling, assign_source_name(artifact, side, description, scratch), spelling, note, scratch)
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
	message, message_ok := compose_message(state, "Default parameter cannot be another parameter", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Do not name another parameter in a default value."})
}

@(private="package")
emit_default_const :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Default parameter must be a constant, got ", spelling, "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Use a compile-time known constant."})
}

@(private="package")
emit_default_assign :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal, note: string, scratch: mem.Allocator) {
	message, message_ok := compose_assign_value(state, spelling, source, goal, " in parameter value")
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if len(note) > 0 {
		owned, own_ok := own_note(note, scratch)
		if !own_ok {state.exhausted = true; return}
		notes = owned
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, notes, "Convert the default to the binding type explicitly."})
}

@(private="package")
emit_default_enum :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Convert the default to the binding type explicitly."})
}

@(private="package")
emit_default_convert :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string, suggest_false: bool, zero_suggestion: string) {
	message, message_ok := compose_got_convert_with_bool_hint(state, spelling, goal, source, folded, suggest_false)
	if message_ok && len(zero_suggestion) > 0 {message, message_ok = compose_message(state, message, " - Did you want '", zero_suggestion)}
	if message_ok && len(zero_suggestion) > 0 {message, message_ok = compose_message(state, message, "'?", "")}
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Convert the default to the binding type explicitly."})
}

@(private="package")
emit_default_untyped :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, suggestion: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if message_ok && len(suggestion) > 0 { message, message_ok = compose_message(state, message, " - Did you want '", suggestion) }
	if message_ok && len(suggestion) > 0 { message, message_ok = compose_message(state, message, "'?", "") }
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Convert the default to the binding type explicitly."})
}

@(private="package")
emit_default_truncated :: proc(state: ^name_check_state, span: source.Span, spelling, goal, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Provide a whole default for the binding type."})
}

@(private="package")
emit_default_numeric :: proc(state: ^name_check_state, span: source.Span, spelling, folded, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) {
	first := fold_or_spelling(folded, spelling)
	head, head_ok := compose_numeric_head(state, first, spelling, goal)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	note, note_ok := compose_numeric_bound_note(state, goal, bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, head, nil, notes, "Give the default a value the binding type can represent."})
}

// Checks the resolved type of one parameter carrying #no_alias.
// The caller supplies the declaration's first-token span.
@(require_results)
check_no_alias_parameter :: proc(artifact: Artifact, parameter: Type_ID, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	valid, type_error := is_no_alias_parameter_type(artifact, parameter)
	if type_error != .None { return 0, type_error }
	if valid { return 0, .None }
	return report_no_alias_nonpointer(&state, span)
}

// Reports a parameter whose syntax establishes a non-pointer type, even
// when an inner type has not resolved yet.
@(require_results)
check_no_alias_nonpointer :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	return report_no_alias_nonpointer(&state, span)
}

@(private="package", require_results)
report_no_alias_nonpointer :: proc(state: ^name_check_state, span: source.Span) -> (int, Error) {
	append_message(state, diagnostic.Message{"SEM017", .Error, span, "'#no_alias' can only be applied to pointer-like type parameters", nil, nil, "Use a pointer-like parameter type or remove the prefix."})
	return drained(state)
}

// Answers whether a resolved type is eligible for a no-alias parameter.
@(require_results)
is_no_alias_parameter_type :: proc(artifact: Artifact, parameter: Type_ID) -> (bool, Error) {
	base, base_ok := unwrap_distinct(artifact, parameter)
	if !base_ok { return false, .Invalid_Type }
	info, info_error := type_info(artifact, base)
	if info_error != .None { return false, info_error }
	basic := retained_legacy_basic(info)
	return info.kind == .Pointer || info.kind == .Multi_Pointer || info.kind == .Raw_Pointer ||
	       info.kind == .CString || info.kind == .Proc ||
	       basic == .Rawptr || basic == .CString || basic == .CString16, .None
}

// Infers the default type of a non-nil parameter value.
@(require_results)
infer_parameter_default_type :: proc(artifact: Artifact, value: Operand, description: target.Description) -> (Type_ID, Error) {
	side, side_error := classify(artifact, value, description)
	if side_error != .None { return 0, side_error }
	return infer_default_type(artifact, side)
}

@(require_results)
check_parameter_nil_inference :: proc(span: source.Span, no_capture: bool, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	notes: []string
	if no_capture {
		owned, own_ok := own_note("\t'#no_capture' does not currently do anything useful", scratch)
		if !own_ok {return 0, .Allocation_Failed}
		notes = owned
	}
	append_message(&state, diagnostic.Message{"SEM017", .Error, span, "Cannot determine parameter type from a nil", nil, notes, "Give the parameter an explicit type."})
	return drained(&state)
}

// Checks one resolved parameter carrying #by_ptr. A bare type variable
// remains eligible until its inferred type is checked at instantiation.
@(require_results)
check_by_ptr_parameter :: proc(artifact: Artifact, parameter: Type_ID, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	pointer_like, type_error := is_no_alias_parameter_type(artifact, parameter)
	if type_error != .None { return 0, type_error }
	if !pointer_like { return 0, .None }
	return report_by_ptr_pointer(&state, span)
}

// Reports an outer pointer-like type even when its element is unresolved.
@(require_results)
check_by_ptr_pointer :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	return report_by_ptr_pointer(&state, span)
}

@(private="package", require_results)
report_by_ptr_pointer :: proc(state: ^name_check_state, span: source.Span) -> (int, Error) {
	append_message(state, diagnostic.Message{"SEM017", .Error, span, "'#by_ptr' can only be applied to non-pointer-like parameters", nil, nil, "Use a non-pointer parameter type or remove the prefix."})
	return drained(state)
}

// Checks a no-capture parameter once its type is fully resolved.
@(require_results)
check_no_capture_parameter :: proc(artifact: Artifact, parameter: Type_ID, span: source.Span, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if _, type_error := type_info(artifact, parameter); type_error != .None { return 0, type_error }
	if semantic_has_poly := pattern_has_poly_var(artifact, parameter, 0); semantic_has_poly { return 0, .None }
	pointer_like, type_error := is_no_alias_parameter_type(artifact, parameter)
	if type_error != .None { return 0, type_error }
	return report_no_capture(&state, span, pointer_like, scratch)
}

// Reports a resolved outer type shape without needing its inner type.
@(require_results)
check_no_capture_shape :: proc(span: source.Span, pointer_like: bool, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	return report_no_capture(&state, span, pointer_like, scratch)
}

@(private="package", require_results)
report_no_capture :: proc(state: ^name_check_state, span: source.Span, pointer_like: bool, scratch: mem.Allocator) -> (int, Error) {
	if state.diagnostics >= len(state.messages) { state.exhausted = true; return drained(state) }
	message := "'#no_capture' can only be applied to pointer-like types"
	notes: []string
	if pointer_like {
		message = "'#no_capture' is currently reserved for future use"
	} else {
		note_ok: bool
		notes, note_ok = own_note("\t'#no_capture' does not currently do anything useful", scratch)
		if !note_ok { return state.diagnostics, .Allocation_Failed }
	}
	append_message(state, diagnostic.Message{"SEM017", .Error, span, message, nil, notes, "Remove the prefix from this parameter."})
	return drained(state)
}

// Answers whether a resolved parameter type is an integer or enum, including
// transparent aliases and distinct wrappers.
@(require_results)
is_any_int_parameter_type :: proc(artifact: Artifact, parameter: Type_ID) -> (bool, Error) {
	base, base_error := retained_underlying_type(artifact, parameter)
	if base_error != .None { return false, base_error }
	info, info_error := type_info(artifact, base)
	if info_error != .None { return false, info_error }
	if info.kind == .Integer || info.kind == .Enum {return true, .None}
	kind := retained_legacy_basic(info)
	return kind >= .I8 && kind <= .Uintptr || kind >= .I16le && kind <= .U128be, .None
}

// Checks one resolved #any_int parameter and reports its rendered type.
@(require_results)
check_any_int_parameter :: proc(artifact: Artifact, parameter, specialization: Type_ID, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if specialization != 0 {
		if _, spec_error := type_info(artifact, specialization); spec_error != .None { return 0, spec_error }
	}
	valid, type_error := is_any_int_parameter_type(artifact, parameter)
	if type_error != .None { return 0, type_error }
	if valid { return 0, .None }
	spelling := cast_goal_spelling(artifact, parameter, description, scratch)
	if spelling == "the operand type" {
		if rendered, rendered_ok := render_deref_type(artifact, parameter, description, scratch); rendered_ok { spelling = rendered }
	}
	if specialization != 0 {
		specialized := cast_goal_spelling(artifact, specialization, description, scratch)
		combined, combined_ok := compose_message(&state, spelling, "/", specialized)
		if !combined_ok { return 0, .Exhausted }
		spelling = combined
	}
	message, message_ok := compose_message(&state, "A parameter with '#any_int' must be an integer, got ", spelling, "")
	if !message_ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Use an integer parameter type or remove the prefix."})
	return drained(&state)
}

// Reports a parameter whose type name could not be resolved.
@(require_results)
check_any_int_invalid :: proc(span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	return check_any_int_invalid_shape("invalid type", span, messages, labels, text)
}

// Reports a parameter with a caller-rendered unresolved type shape.
@(require_results)
check_any_int_invalid_shape :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "A parameter with '#any_int' must be an integer, got ", spelling, "")
	if !ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM017", .Error, span, message, nil, nil, "Use an integer parameter type or remove the prefix."})
	return drained(&state)
}

// Reports a declared value used in a parameter type position.
@(require_results)
check_parameter_value_type :: proc(name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "'", name, "' used as a type when not a type")
	if !ok { return 0, .Exhausted }
	append_message(&state, diagnostic.Message{"SEM025", .Error, span, message, nil, nil, "Use a type name for the parameter."})
	return drained(&state)
}
