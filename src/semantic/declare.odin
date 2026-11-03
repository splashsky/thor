package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Declaration and assignment checking over resolved values (see
// declare-checking.md). Declarations match names against values with
// optional declared types and constant requirements; assignments match
// targets against values with mutability and optional compound
// operators. Values arrive already classified as operands; multi-value
// results arrive expanded with expands set when a single call produced
// them. Construction failures return Errors; language violations
// report SEM016 into caller buffers, except shared operator rules
// (constant-only string concatenation, shift counts) which keep their
// SEM009 diagnostics. Successful declarations answer one type per
// name through types_out; zero initialization fills the declared type
// with no values. Evaluation order across pairs is a lowering
// concern: pairs check independently in order.

// One declared name with its span for diagnostics.
Declare_Name :: struct {
	name: string,
	span: source.Span,
}

// One value with the span covering it for diagnostics. Spelling is
// the driver-rendered source text, quoted into diagnostics; folded
// is the driver-rendered spelling of the folded constant placed
// after `got`, reusing the spelling when empty; name carries the
// bare-identifier name when the value is one and is empty otherwise;
// poisoned marks values whose own checking already reported,
// suppressing follow-on diagnostics.
Declare_Value :: struct {
	span:     source.Span,
	value:    Operand,
	spelling: string,
	folded:   string,
	name:     string,
	poisoned: bool,
	// The value's evaluation reported only undeclared names
	// starting at its own position, or a bare use still does not
	// resolve, so a constant follow-on would double-report the
	// same failure.
	only_undeclared: bool,
	// A structural value error has already been reported.
	structural_failure: bool,
	// The value is the `nil` literal, which carries no operand: it
	// converts toward nilable goals and reports otherwise.
	is_nil: bool,
	// Invalid-type rendering (such as `^invalid type`) for values
	// the driver evaluated to a type instead of a value: these
	// skip conversion and report the assign-a-type shape. Empty
	// for valid values.
	invalid_text: string,
	// The driver verified eligibility for the address-taking hint.
	addressable: bool,
}

// Conversion-failure position: selects the `Cannot assign` tail,
// and constant declarations additionally note the declared name for
// identifier values.
Declare_Site :: enum {
	Variable,   // `in a variable declaration`.
	Constant,   // `in a constant declaration`, plus the name-site note.
	Assignment, // `in assignment`.
	Or_Else,    // `in or_else`.
}

// One assignment target: its type must already be resolved, and only
// mutable targets accept new values.
Assign_Target :: struct {
	name:          string,
	span:          source.Span,
	type:          Type_ID,
	mutable:       bool,
	type_spelling: string,
}

// Compound assignment operators. There is no Xor_Assign: `^` parses as
// dereference, and no And_Not_Assign: `&^=` is not valid syntax.
Assign_Op :: enum {
	None,
	Invalid,
	Add,
	Sub,
	Mul,
	Quo,
	Rem,
	Shl,
	Shr,
	Bit_And,
	Bit_Or,
}

// Declares names with values. A zero declared type infers one default
// per value; an empty value list zero-initializes the declared type.
// Only the first missing value of an expanded call reports per name;
// plain arity mismatches report the counts once.
@(require_results)
check_declare :: proc(artifact: Artifact, names: []Declare_Name, declared: Type_ID, declared_spelling: string, values: []Declare_Value, expands: bool, is_const: bool, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, types_out: []Type_ID) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if len(names) == 0 {
		return drained(&state)
	}
	if len(types_out) < len(names) {
		return 0, .Too_Small
	}
	if len(values) == 0 {
		if declared == 0 {
			emit_count_mismatch(&state, span, len(names), 0)
			return drained(&state)
		}
		for i in 0..<len(names) {
			types_out[i] = declared
		}
		return drained(&state)
	}
	bound := check_arity(&state, span, names, len(values), expands)
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	siblings: Sibling_Failure
	for i in 0..<bound {
		if sibling_suppressed(siblings, values[i].span, i) {
			types_out[i] = declared
			continue
		}
		if len(values[i].invalid_text) > 0 {
			// Constant declarations never report assign-a-type:
			// a constant type value aliases through the driver
			// path, and anything else already reported at its
			// own site, matching the reference.
			if !is_const {
				emit_invalid_type_decl(&state, values[i].span, values[i].invalid_text, names[i].name, declared == 0, scratch)
			}
			note_sibling_failure(&siblings, values[i].span, i)
			types_out[i] = declared
			continue
		}
		if values[i].poisoned {
			note_sibling_failure(&siblings, values[i].span, i)
			// Undeclared-only failures already concluded at the use;
			// anything else keeps the invalid-declaration shape.
			if is_const && !values[i].only_undeclared && !values[i].structural_failure {
				emit_invalid_decl(&state, values[i].span, values[i].spelling)
			}
			types_out[i] = declared
			continue
		}
		side: Side
		if values[i].is_nil {
			if is_const {
				types_out[i] = 0
				emit_const_value(&state, values[i].span, values[i].spelling)
				continue
			}
			if declared == 0 {
				types_out[i] = 0
				emit_untyped_nil(&state, names[i].span)
				continue
			}
			side = Side{class = .Untyped_Nil, text = values[i].spelling, has_text = true}
		} else {
			classified, side_error := classify(artifact, values[i].value, description)
			if side_error != .None {
				return state.diagnostics, side_error
			}
			side = classified
			if is_const && side.constant != 0 && side_is_proc_value(artifact, side) {
				constant, constant_error := constant_info(artifact, side.constant)
				if constant_error != .None { return state.diagnostics, constant_error }
				if constant.kind == .Nil {
					append_message(&state, diagnostic.Message{"SEM016", .Error, point_at(names[i].span), "Illegal declaration of a constant procedure value", nil, nil, "Use a variable for the procedure value."})
					types_out[i] = 0
					continue
				}
			}
			if is_const && side.constant == 0 {
				types_out[i] = 0
				if declared != 0 && len(values[i].name) > 0 {
					emit_const_assign(&state, names[i].span, values[i].name, assign_source_name(artifact, side, description, scratch), type_spelling_or(declared_spelling, artifact, declared, description))
				}
				if !side_is_proc_value(artifact, side) {
					emit_const_value(&state, values[i].span, values[i].spelling)
				}
				continue
			}
		}
		goal := declared
		if goal == 0 {
			inferred, inferred_error := infer_default_type(artifact, side)
			if inferred_error != .None {
				return state.diagnostics, inferred_error
			}
			goal = inferred
			data, data_error = artifact_data(artifact)
			if data_error != .None {
				return 0, data_error
			}
		}
		site := Declare_Site.Variable
		if is_const {
			site = .Constant
		}
		goal_spelling := ""
		if goal == declared {
			goal_spelling = assign_goal_spelling(artifact, goal, declared_spelling, description, scratch)
		}
		fits := convert_declare_value(artifact, data, goal, goal_spelling, side, values[i], site, names[i].span, false, description, scratch, &state)
		if !fits {
			note_sibling_failure(&siblings, values[i].span, i)
		}
		types_out[i] = goal
	}
	for i in bound..<len(names) {
		types_out[i] = 0
	}
	return drained(&state)
}

// Converts one fallback value to an optional exit's first result type.
@(require_results)
check_or_else_value :: proc(artifact: Artifact, goal: Type_ID, goal_spelling: string, value: Declare_Value, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	data, data_error := artifact_data(artifact)
	if data_error != .None {return 0, data_error}
	if goal == 0 {return 0, .Invalid_Type}
	if _, type_error := type_info(artifact, goal); type_error != .None {return 0, type_error}
	if value.poisoned || len(value.invalid_text) > 0 {return 0, .Invalid_Value}
	side: Side
	if value.is_nil {
		side = Side{class = .Untyped_Nil, text = value.spelling, has_text = true}
	} else {
		classified, side_error := classify(artifact, value.value, description)
		if side_error != .None {return 0, side_error}
		side = classified
	}
	rendered := assign_goal_spelling(artifact, goal, goal_spelling, description, scratch)
	if base, base_ok := unwrap_distinct(artifact, goal); base_ok {
		if info, info_error := type_info(artifact, base); info_error == .None && info.kind == .Union {
			if nominal, nominal_ok := render_member_nominal(artifact, goal, scratch); nominal_ok {rendered = nominal}
		}
	}
	_ = convert_declare_value(artifact, data, goal, rendered, side, value, .Or_Else, value.span, false, description, scratch, &state)
	return drained(&state)
}

// Assigns values to targets with an optional compound operator. Plain
// assignment converts each value toward its target type; compound
// assignment needs exactly one target and one value, then checks
// operator validity, then converts, reusing the operator slice's
// shift and string-concatenation rules.
@(require_results)
// Count mismatches locate the first target name, matching the
// reference, rather than the whole assignment statement.
check_assign :: proc(artifact: Artifact, targets: []Assign_Target, values: []Declare_Value, expands: bool, op: Assign_Op, op_span: source.Span, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if op == .Invalid {
		return 0, .Invalid_Kind
	}
	if len(targets) == 0 {
		return drained(&state)
	}
	at := targets[0].span
	if len(values) == 0 {
		emit_count_mismatch(&state, at, len(targets), 0)
		return drained(&state)
	}
	if op != .None && (len(targets) != 1 || len(values) != 1) {
		emit_compound_arity(&state, op_span, assign_op_text(op))
		return drained(&state)
	}
	names := make([]Declare_Name, len(targets), scratch)
	if names == nil {
		return 0, .Allocation_Failed
	}
	defer delete(names, scratch)
	for target, i in targets {
		names[i] = Declare_Name{target.name, target.span}
	}
	bound := check_arity(&state, at, names, len(values), expands)
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	siblings: Sibling_Failure
	for i in 0..<bound {
		if is_blank(targets[i].name) {
			// Blank targets discard: untyped values fit without a
			// goal type, so only the shared sibling guards, the
			// compound-operator blank, and untyped nil report.
			// This precedes the type check since blank targets
			// carry no type for untyped values. Invalid-type
			// values stay silent here: they already reported
			// through evaluation (and `_ = int` is clean in the
			// reference), unlike non-blank targets which take
			// the assign-a-type follow-up.
			if sibling_suppressed(siblings, values[i].span, i) {
				continue
			}
			if values[i].poisoned {
				note_sibling_failure(&siblings, values[i].span, i)
				continue
			}
			if op != .None {
				emit_blank_target(&state, targets[i].span)
				continue
			}
			if values[i].is_nil {
				emit_blank_nil(&state, values[i].span)
				continue
			}
			continue
		}
		if targets[i].type == 0 {
			return state.diagnostics, .Unresolved
		}
		if !targets[i].mutable && op == .None && !values[i].poisoned {
			emit_immutable(&state, targets[i].span, targets[i].name)
		}
		if sibling_suppressed(siblings, values[i].span, i) {
			continue
		}
		if len(values[i].invalid_text) > 0 {
			if op == .None {
				emit_invalid_type_assign(&state, values[i].span, values[i].invalid_text)
			} else {
				emit_compound_type_value(&state, values[i].span, values[i].invalid_text)
			}
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		if values[i].poisoned {
			note_sibling_failure(&siblings, values[i].span, i)
			continue
		}
		side: Side
		if values[i].is_nil {
			side = Side{class = .Untyped_Nil, text = values[i].spelling, has_text = true}
		} else {
			classified, side_error := classify(artifact, values[i].value, description)
			if side_error != .None {
				return state.diagnostics, side_error
			}
			side = classified
		}
		goal, goal_error := type_identity(artifact, targets[i].type)
		if goal_error != .None {
			return state.diagnostics, goal_error
		}
		if op == .None {
			fits := convert_declare_value(artifact, data, goal, assign_goal_spelling(artifact, goal, targets[i].type_spelling, description, scratch), side, values[i], .Assignment, {}, false, description, scratch, &state)
			if !fits {
				note_sibling_failure(&siblings, values[i].span, i)
			}
			continue
		}
		before := state.diagnostics
		if compound_error := check_compound_value(artifact, data, goal, assign_goal_spelling(artifact, goal, targets[i].type_spelling, description, scratch), side, values[i], targets[i].name, targets[i].span, op, op_span, description, scratch, &state); compound_error != .None {
			return state.diagnostics, compound_error
		}
		if !targets[i].mutable && state.diagnostics == before {
			emit_immutable(&state, targets[i].span, targets[i].name)
		}
	}
	return drained(&state)
}

// Goal spelling for one assignment target, plain or compound:
// anonymous structs normalize to the structural spelling instead
// of verbatim source (reference `struct {x: int}` over written
// `struct{x: int}`); every other goal keeps the driver spelling
// when present, otherwise the nominal name, the structural
// spelling, and the legacy wording. Anything unreadable keeps
// the fallback so callers never guess.
@(private="package", require_results)
assign_goal_spelling :: proc(artifact: Artifact, goal: Type_ID, spelling: string, description: target.Description, scratch: mem.Allocator) -> string {
	if len(spelling) > 0 {
		if structural, structural_ok := anon_struct_goal_spelling(artifact, goal, description, scratch); structural_ok {
			return structural
		}
		return spelling
	}
	if nominal, nominal_ok := render_member_nominal(artifact, goal, scratch); nominal_ok {
		return nominal
	}
	if rendered, rendered_ok := render_member_type(artifact, goal, description, scratch); rendered_ok {
		return rendered
	}
	if rendered, rendered_ok := render_deref_type(artifact, goal, description, scratch); rendered_ok {
		return rendered
	}
	return target_spelling(artifact, goal, description)
}

// Renders one anonymous struct goal structurally for assignment
// heads, so verbatim source never leaks into diagnostics.
// Anything named, non-struct, or unreadable answers unhappy.
@(private="package", require_results)
anon_struct_goal_spelling :: proc(artifact: Artifact, goal: Type_ID, description: target.Description, scratch: mem.Allocator) -> (string, bool) {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None || canonical == 0 {
		return "", false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None || info.kind != .Struct {
		return "", false
	}
	if _, nominal_ok := render_member_nominal(artifact, canonical, scratch); nominal_ok {
		return "", false
	}
	return render_member_type(artifact, goal, description, scratch)
}

// Reports arity once with per-name follow-ups for expanded calls, and
// answers how many pairs bind.
@(private="package", require_results)
check_arity :: proc(state: ^name_check_state, span: source.Span, names: []Declare_Name, count: int, expands: bool) -> int {
	if len(names) == count {
		return count
	}
	emit_count_mismatch(state, span, len(names), count)
	if expands && len(names) > count {
		for i in count..<len(names) {
			emit_missing_expression(state, names[i].span, names[i].name)
		}
	}
	return min(len(names), count)
}

// Converts one value toward its goal type, reporting SEM016 on
// failure. Answers whether the pair fits. Values render with the
// driver spelling; the folded spelling follows `got`. Constant
// declarations note the declared name for identifier values before
// the value diagnostic. Untyped integer overflow toward an integer
// goal takes the numeric shape with the violated bound.
@(private="package", require_results)
convert_declare_value :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, goal_spelling: string, side: Side, value: Declare_Value, site: Declare_Site, name_span: source.Span, strict_any: bool, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> bool {
	if site == .Or_Else && side.boolean_result && side.constant == 0 {
		if handled, fits := or_else_runtime_boolean_union(artifact, goal, goal_spelling, value, description, scratch, state); handled {return fits}
	}
	if site == .Or_Else && side.class == .Untyped_Bool && side.type == 0 {
		if kind, kind_ok := canonical_type_kind(artifact, goal); kind_ok && kind == .Union {
			variant, variant_error := union_untyped_variant(artifact, goal, side, description, scratch)
			if variant_error != .None {state.exhausted = true; return false}
			if variant != 0 {return true}
		}
	}
	conversion, conversion_error := convert_argument(artifact, data, goal, side, description, scratch, strict_any)
	if conversion_error != .None {
		if conversion_error == .Allocation_Failed {
			state.exhausted = true
		}
		return false
	}
	spelling := type_spelling_or(goal_spelling, artifact, goal, description)
	if conversion.kind == .Fits {
		return true
	}
	if site == .Constant && len(value.name) > 0 {
		emit_const_assign(state, name_span, value.name, assign_source_name(artifact, side, description, scratch), spelling)
	}
	if conversion.close_variant != 0 {
		close_spelling := target_spelling(artifact, conversion.close_variant, description)
		if site == .Or_Else && side.class == .Untyped_Bool && side.type == 0 {
			variant_base, base_ok := unwrap_distinct(artifact, conversion.close_variant)
			if base_ok {
				info, info_error := type_info(artifact, variant_base)
				if info_error == .None && info.kind == .Array {
					leaf, leaf_ok := array_leaf_type(artifact, conversion.close_variant)
					if leaf_ok && is_integer_goal(artifact, leaf) {
						leaf_spelling := assign_goal_spelling(artifact, leaf, "", description, scratch)
						emit_declare_untyped(state, value.span, value.spelling, leaf_spelling, "untyped bool")
						return false
					}
				}
			}
		}
		if site == .Or_Else && !side.boolean_result && side.class == .Untyped_Bool && side.text == "false" && is_integer_goal(artifact, conversion.close_variant) {
			message, message_ok := compose_convert(state, value.spelling, close_spelling, conversion.source)
			if message_ok {message, message_ok = compose_message(state, message, " - Did you want '{}'?", "")}
			if !message_ok {state.exhausted = true; return false}
			append_message(state, diagnostic.Message{"SEM016", .Error, value.span, message, nil, nil, "Convert the value to the target type explicitly."})
			return false
		}
		close_notes, close_notes_ok := compose_enum_suggest_notes(state, artifact, conversion.close_variant, side.class == .Untyped_String, scratch)
		if !close_notes_ok {
			state.exhausted = true
			return false
		}
		emit_declare_enum(state, value.span, value.spelling, close_spelling, conversion.source, close_notes)
		return false
	}
	if conversion.list_variants != nil {
		if site == .Or_Else {
			head, head_ok := compose_convert(state, value.spelling, spelling, conversion.source)
			if head_ok && (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) {
				suggestion := " - Did you want 'nil'?"
				if !goal_is_nilable(artifact, goal) {suggestion = " - Did you want '{}'?"}
				head, head_ok = compose_message(state, head, suggestion, "")
			}
			notes, notes_ok := compare_union_notes(state, artifact, spelling, conversion.list_variants, conversion.list_ambiguous, description, scratch)
			if !head_ok || !notes_ok {state.exhausted = true; return false}
			append_message(state, diagnostic.Message{"SEM016", .Error, value.span, head, nil, notes, "Convert the value to the target type explicitly."})
			return false
		}
		emit_declare_union(state, value.span, value.spelling, spelling, conversion.source, conversion.list_variants, conversion.list_ambiguous, artifact, description, scratch)
		return false
	}
	if site == .Or_Else && side.boolean_result && side.constant == 0 {
		base, base_ok := unwrap_distinct(artifact, goal)
		if base_ok {
			info, info_error := type_info(artifact, base)
			if info_error == .None && info.kind == .Array {
				emit_declare_untyped(state, value.span, value.spelling, spelling, "untyped bool")
				return false
			}
		}
	}
	if site == .Or_Else && ((side.class == .Untyped_Bool && side.type == 0) || (side.boolean_result && side.constant != 0)) {
		base, base_ok := unwrap_distinct(artifact, goal)
		if base_ok {
			info, info_error := type_info(artifact, base)
			if info_error == .None && info.kind == .Array {
				leaf, leaf_ok := array_leaf_type(artifact, goal)
				if leaf_ok && is_integer_goal(artifact, leaf) {
					leaf_spelling := assign_goal_spelling(artifact, leaf, "", description, scratch)
					emit_declare_untyped(state, value.span, value.spelling, leaf_spelling, "untyped bool")
					return false
				}
			}
		}
	}
	if side.boolean_result && (conversion.kind == .Convert || conversion.kind == .Close) {
		emit_boolean_result_conversion(state, value.span, value.spelling, spelling, side, is_integer_goal(artifact, goal), "SEM016", "Convert the value to the target type explicitly.")
		return false
	}
	switch conversion.kind {
	case .Fits:
		return true
	case .Truncates:
		emit_truncated_value(state, value.span, value.spelling, spelling, conversion.shown)
		return false
	case .Convert:
		if site == .Or_Else && side.type == 0 && side.constant != 0 {
			base, base_ok := unwrap_distinct(artifact, goal)
			if base_ok {
				info, info_error := type_info(artifact, base)
				if info_error == .None && info.kind == .Enum {
					notes, notes_ok := compose_enum_suggest_notes(state, artifact, base, side.class == .Untyped_String, scratch)
					if !notes_ok {state.exhausted = true; return false}
					message, message_ok := compose_convert(state, value.spelling, spelling, conversion.source)
					if message_ok && (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) {
						message, message_ok = compose_message(state, message, " - Did you want 'nil'?", "")
					}
					if !message_ok {state.exhausted = true; return false}
					append_message(state, diagnostic.Message{"SEM016", .Error, value.span, message, nil, notes, "Convert the value to the target type explicitly."})
					return false
				}
			}
		}
		if goal_is_enum(artifact, goal) {
			notes, notes_ok := compose_enum_suggest_notes(state, artifact, goal, side.class == .Untyped_String, scratch)
			if !notes_ok {
				state.exhausted = true
				return false
			}
			emit_declare_enum(state, value.span, value.spelling, spelling, conversion.source, notes)
			return false
		}
		if signed, bits, goal_ok := int_goal_bits(artifact, goal); goal_ok && side.class == .Untyped_Int {
			emit_numeric_overflow(state, value.span, value, spelling, signed, bits, scratch)
			return false
		}
		if site == .Or_Else && side.type == 0 && side.constant != 0 && or_else_nil_hint_goal(artifact, goal) {
			message, message_ok := compose_convert(state, value.spelling, spelling, conversion.source)
			if message_ok && (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) {
				message, message_ok = compose_message(state, message, " - Did you want 'nil'?", "")
			}
			if !message_ok {state.exhausted = true; return false}
			append_message(state, diagnostic.Message{"SEM016", .Error, value.span, message, nil, nil, "Convert the value to the target type explicitly."})
			return false
		}
		if side.type == 0 && side.constant != 0 && goal_takes_untyped_head(artifact, goal) {
			if site == .Or_Else && (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) {
				base, base_ok := unwrap_distinct(artifact, goal)
				if base_ok {
					info, info_error := type_info(artifact, base)
					if info_error == .None && info.kind == .Struct {
						message, message_ok := compose_convert(state, value.spelling, spelling, conversion.source)
						if message_ok {message, message_ok = compose_message(state, message, " - Did you want '{}'?", "")}
						if !message_ok {state.exhausted = true; return false}
						append_message(state, diagnostic.Message{"SEM016", .Error, value.span, message, nil, nil, "Convert the value to the target type explicitly."})
						return false
					}
				}
			}
			emit_declare_untyped(state, value.span, value.spelling, spelling, conversion.source)
			return false
		}
		if site == .Or_Else && (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && zero_constant_text(side.text) {
			base, base_ok := unwrap_distinct(artifact, goal)
			if base_ok {
				info, info_error := type_info(artifact, base)
				if info_error == .None && (info.kind == .Raw_Pointer || info.kind == .Typeid || info.kind == .CString || info.kind == .String) {
					message, message_ok := compose_got_convert(state, value.spelling, spelling, conversion.source, declare_folded(value))
					suggestion := " - Did you want 'nil'?"
					if info.kind == .CString || info.kind == .String {suggestion = " - Did you want '\"\"'?"}
					if message_ok {message, message_ok = compose_message(state, message, suggestion, "")}
					if !message_ok {state.exhausted = true; return false}
					append_message(state, diagnostic.Message{"SEM016", .Error, value.span, message, nil, nil, "Convert the value to the target type explicitly."})
					return false
				}
			}
		}
		suggest_false := untyped_zero_boolean_goal(artifact, goal, side)
		emit_declare_convert(state, value.span, value.spelling, spelling, conversion.source, declare_folded(value), suggest_false)
		return false
	case .Close:
		if site == .Or_Else && side.class == .Untyped_Bool && side.text == "false" && is_integer_goal(artifact, goal) {
			message, message_ok := compose_convert(state, value.spelling, spelling, conversion.source)
			if message_ok {message, message_ok = compose_message(state, message, " - Did you want '{}'?", "")}
			if !message_ok {state.exhausted = true; return false}
			append_message(state, diagnostic.Message{"SEM016", .Error, value.span, message, nil, nil, "Convert the value to the target type explicitly."})
			return false
		}
		close_notes, close_notes_ok := compose_enum_suggest_notes(state, artifact, goal, side.class == .Untyped_String, scratch)
		if !close_notes_ok {
			state.exhausted = true
			return false
		}
		emit_declare_enum(state, value.span, value.spelling, spelling, conversion.source, close_notes)
		return false
	case .Assign:
		note, note_ok := pointer_hint_note(artifact, goal, side, value.spelling, value.addressable, state)
		if note_ok && len(note) == 0 {
			note, note_ok = pointer_strip_note(artifact, goal, side, value.spelling, state)
		}
		if note_ok && len(note) == 0 {
			note, note_ok = assign_cast_note(artifact, goal, side.type, state, spelling)
		}
		if !note_ok {
			state.exhausted = true
			return false
		}
		emit_assign_value(state, value.span, value.spelling, assign_source_name(artifact, side, description, scratch), spelling, site, note, scratch)
		return false
	}
	return false
}

// Selects a runtime boolean result against union variants, preferring scalar
// booleans over boolean arrays and retaining ambiguity among equal candidates.
@(private="package", require_results)
or_else_runtime_boolean_union :: proc(artifact: Artifact, goal: Type_ID, goal_spelling: string, value: Declare_Value, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> (handled, fits: bool) {
	base, base_ok := unwrap_distinct(artifact, goal)
	if !base_ok {return false, false}
	info, info_error := type_info(artifact, base)
	if info_error != .None || info.kind != .Union {return false, false}
	variants := make([dynamic]Type_ID, 0, 4, scratch)
	scalars := make([dynamic]Type_ID, 0, 4, scratch)
	arrays := make([dynamic]Type_ID, 0, 4, scratch)
	if variants == nil || scalars == nil || arrays == nil {state.exhausted = true; return true, false}
	if collect_union_variants(artifact, info.members, &variants) != .None {state.exhausted = true; return true, false}
	has_any := false
	for variant in variants {
		kind, kind_ok := canonical_type_kind(artifact, variant)
		if !kind_ok {state.exhausted = true; return true, false}
		if kind == .Boolean && append(&scalars, variant) != 1 {state.exhausted = true; return true, false}
		if kind == .Any {has_any = true}
		if kind == .Array {
			leaf, leaf_ok := array_leaf_type(artifact, variant)
			if leaf_ok && is_boolean_goal(artifact, leaf) && append(&arrays, variant) != 1 {state.exhausted = true; return true, false}
		}
	}
	matches := scalars[:]
	if len(matches) == 0 {matches = arrays[:]}
	if len(matches) == 1 {return true, true}
	if len(matches) == 0 && has_any {
		emit_declare_untyped(state, value.span, value.spelling, "any", "untyped bool")
		return true, false
	}
	listed := variants[:]
	if len(matches) > 1 {listed = matches}
	head, head_ok := compose_convert(state, value.spelling, goal_spelling, "untyped bool")
	notes, notes_ok := compare_union_notes(state, artifact, goal_spelling, listed, len(matches) > 1, description, scratch)
	if !head_ok || !notes_ok {state.exhausted = true; return true, false}
	append_message(state, diagnostic.Message{"SEM016", .Error, value.span, head, nil, notes, "Convert the value to the target type explicitly."})
	return true, false
}

@(private="package", require_results)
or_else_nil_hint_goal :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	base, base_ok := unwrap_distinct(artifact, goal)
	if !base_ok {return false}
	info, info_error := type_info(artifact, base)
	if info_error != .None {return false}
	#partial switch info.kind {
	case .Pointer, .Multi_Pointer, .Slice, .Map, .Proc:
		return true
	}
	return false
}

// Answers the signedness and width of an integer goal for the
// numeric overflow shape. Anything else reports false and the caller
// falls back to the `got` shape.
@(private="package", require_results)
int_goal_bits :: proc(artifact: Artifact, goal: Type_ID) -> (signed: bool, bits: u16, ok: bool) {
	unwrapped, unwrap_ok := unwrap_distinct(artifact, goal)
	if !unwrap_ok {
		return false, 0, false
	}
	info, info_error := type_info(artifact, unwrapped)
	if info_error != .None || info.kind != .Integer {
		return false, 0, false
	}
	return info.signed, info.bits, true
}

// Whether an untyped conversion failure toward a goal takes the
// reference `Cannot convert untyped value` head instead of the
// `got` shape: array, slice, map, pointer, struct, procedure, and
// bit-set goals, including through distinct bindings. Integer,
// float, boolean, string, enum, union, and other goals keep their
// own shapes; multi-pointer goals stay unprobed on the `got` path.
@(private="package", require_results)
goal_takes_untyped_head :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	current := goal
	for _ in 0..=64 {
		canonical, canonical_error := type_identity(artifact, current)
		if canonical_error != .None || canonical == 0 {
			return false
		}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {
			return false
		}
		#partial switch info.kind {
		case .Array, .Slice, .Map, .Matrix, .Pointer, .Struct, .Proc, .Bit_Set:
			return true
		case .Distinct:
			if info.elem_a == 0 {
				return false
			}
			current = info.elem_a
		case:
			return false
		}
	}
	return false
}

// Reports one untyped conversion failure toward an aggregate,
// pointer, procedure, or bit-set goal: the reference head names
// the written value with no `got` tail and carries no notes.
@(private="package")
emit_declare_untyped :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Convert the value to the target type explicitly."})
}

// Whether a conversion goal has integer kind after unwrapping
// distinct bindings. Untyped bools report the legacy shape toward
// these goals and rank closer than hard failures in group trials;
// aliases already resolve through type identity.
@(private="package", require_results)
is_integer_goal :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return false
	}
	current := canonical
	for _ in 0..=64 {
		info, info_error := type_info(artifact, current)
		if info_error != .None {
			return false
		}
		#partial switch info.kind {
		case .Integer:
			return true
		case .Distinct:
			if info.elem_a == 0 {
				return false
			}
			current = info.elem_a
		case:
			return false
		}
	}
	return false
}

@(private="package", require_results)
is_boolean_goal :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	current := goal
	for _ in 0..=64 {
		canonical, canonical_error := type_identity(artifact, current)
		if canonical_error != .None || canonical == 0 {return false}
		info, info_error := type_info(artifact, canonical)
		if info_error != .None {return false}
		#partial switch info.kind {
		case .Boolean:
			return true
		case .Distinct:
			if info.elem_a == 0 {return false}
			current = info.elem_a
		case:
			return false
		}
	}
	return false
}

@(private="package", require_results)
untyped_zero_boolean_goal :: proc(artifact: Artifact, goal: Type_ID, side: Side) -> bool {
	return (side.class == .Untyped_Int || side.class == .Untyped_Float) && side.has_text && (side.text == "0" || side.text == "0/1") && is_boolean_goal(artifact, goal)
}

// Whether a conversion goal is an enum, which reports the legacy
// shape instead of `got` or numeric.
@(private="package", require_results)
goal_is_enum :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	canonical, canonical_error := type_identity(artifact, goal)
	if canonical_error != .None {
		return false
	}
	info, info_error := type_info(artifact, canonical)
	if info_error != .None {
		return false
	}
	return info.kind == .Enum
}

// The driver-rendered type spelling when the driver knows it,
// otherwise the checker's own rendering.
@(private="package", require_results)
type_spelling_or :: proc(spelling: string, artifact: Artifact, goal: Type_ID, description: target.Description) -> string {
	if len(spelling) > 0 {
		return spelling
	}
	return target_spelling(artifact, goal, description)
}

// The `got` spelling: the folded constant when the driver renders
// one, otherwise the source spelling.
@(private="package", require_results)
declare_folded :: proc "contextless" (value: Declare_Value) -> string {
	return fold_or_spelling(value.folded, value.spelling)
}

// Shared across value positions: the folded spelling when present,
// otherwise the source spelling.
@(private="package", require_results)
fold_or_spelling :: proc "contextless" (folded, spelling: string) -> string {
	if len(folded) > 0 {
		return folded
	}
	return spelling
}

// Checks one compound assignment: value conversion first, then
// operator validity against the goal domain, then the operator
// slice's string and shift rules. Shifts convert the amount before
// checking the target, mirroring binary shifts.
@(private="package", require_results)
check_compound_value :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, goal_spelling: string, side: Side, value: Declare_Value, target_name: string, target_span: source.Span, op: Assign_Op, op_span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> Error {
	info, info_error := type_info(artifact, goal)
	if info_error != .None {
		return info_error
	}
	if op == .Shl || op == .Shr {
		if side.class == .Untyped_Bool || side.class == .Untyped_String {
			rendered, rendered_ok := convert_value(side, scratch)
			if !rendered_ok {
				state.exhausted = true
				return .None
			}
			emit_convert(state, value.span, rendered, "untyped integer", domain_name(side))
			return .None
		}
		if info.kind != .Integer {
			emit_shifted(state, target_span, target_name, {})
			return .None
		}
		_, _, _, _, shift_error := check_shift_count(side, value.span, value.spelling, description, scratch, state, true)
		if shift_error != .None {
			return shift_error
		}
		return .None
	}
	// `any` goals keep their operator shapes: untyped values
	// convert strictly, nil and typed outsiders mismatch like the
	// binary expression, and `any` values fall through to the
	// numeric domain error below.
	if canonical, canonical_error := type_identity(artifact, goal); canonical_error != .None {
		return canonical_error
	} else if canonical != 0 {
		if canonical_info, canonical_info_error := type_info(artifact, canonical); canonical_info_error != .None {
			return canonical_info_error
		} else if canonical_info.kind == .Any {
			if value.is_nil {
				statement: [128]u8
				spelled, spelled_ok := compound_spelling(target_name, op, value.spelling, statement[:])
				if !spelled_ok {
					state.exhausted = true
					return .None
				}
				emit_compound_any_mismatch(state, point_at(op_span), spelled, "untyped nil")
				return .None
			}
			if side.type != 0 {
				side_canonical, side_canonical_error := type_identity(artifact, side.type)
				if side_canonical_error != .None {
					return side_canonical_error
				}
				if side_canonical == 0 {
					return .Invalid_Type
				}
				side_info, side_info_error := type_info(artifact, side_canonical)
				if side_info_error != .None {
					return side_info_error
				}
				if side_info.kind != .Any {
					statement: [128]u8
					spelled, spelled_ok := compound_spelling(target_name, op, value.spelling, statement[:])
					if !spelled_ok {
						state.exhausted = true
						return .None
					}
					emit_compound_any_mismatch(state, point_at(op_span), spelled, assign_source_name(artifact, side, description, scratch))
					return .None
				}
			}
		}
	}
	if elementwise_goal(artifact, goal) && op != .Shl && op != .Shr && !value.is_nil {
		return check_compound_matrix(artifact, data, goal, goal_spelling, side, value, target_name, op, op_span, description, scratch, state)
	}
	if !convert_declare_value(artifact, data, goal, goal_spelling, side, value, .Assignment, {}, true, description, scratch, state) {
		return .None
	}
	if !compound_domain_ok(info.kind, op) {
		emit_compound_domain(state, op_span, op)
		return .None
	}
	if info.kind == .Integer && (op == .Quo || op == .Rem) && side.has_text {
		order, compare_error := const_cmp(side.text, "0", scratch)
		if compare_error != .None { return compare_error }
		if order == 0 {
			if op == .Quo {
				emit_division_by_zero(state, value.span, false)
			} else {
				append_message(state, diagnostic.Message{"SEM009", .Error, value.span, REMAINDER_BY_ZERO_TEXT, nil, nil, "Use a nonzero divisor."})
			}
			return .None
		}
	}
	if info.kind == .String {
		emit_nonconstant_concat(state, op_span, false)
	}
	return .None
}

// Whether one compound-assignment goal takes the element-wise
// path: matrices (through distinct wrappers) and fixed arrays
// (through distinct wrappers with nominal shapes below).
// Shifts keep the generic path.
@(private="package", require_results)
elementwise_goal :: proc(artifact: Artifact, goal: Type_ID) -> bool {
	_, _, _, mok := matrix_shape(artifact, goal)
	if mok {
		return true
	}
	_, _, aok := array_shape(artifact, goal)
	return aok
}

// Checks one compound assignment onto a matrix or fixed-array
// goal: matrix division and remainder never apply, typed values
// check structurally (matrices through distinct wrappers,
// arrays nominally) with integer-only bitwise domains, and
// untyped values convert through the declaration entry.
// Findings report `SEM016` at the operator point, matching the
// reference.
@(private="package", require_results)
check_compound_matrix :: proc(artifact: Artifact, data: ^Artifact_Data, goal: Type_ID, goal_spelling: string, side: Side, value: Declare_Value, target_name: string, op: Assign_Op, op_span: source.Span, description: target.Description, scratch: mem.Allocator, state: ^name_check_state) -> Error {
	point := point_at(op_span)
	_, _, _, is_matrix := matrix_shape(artifact, goal)
	if (op == .Quo || op == .Rem) && is_matrix {
		emit_matrix_assign_operator(state, point, assign_op_text(op))
		return .None
	}
	if !is_matrix {
		elem, elem_ok := elementwise_elem(artifact, goal)
		if !elem_ok {return .Invalid_Type}
		if array_boolean_element(artifact, elem) {
			leaf, leaf_ok := array_leaf_type(artifact, elem)
			boolean_scalar := side.class == .Untyped_Bool || side.boolean_result
			if !boolean_scalar && side.type != 0 && leaf_ok {
				equal, equal_error := types_equal(artifact, leaf, side.type)
				boolean_scalar = equal_error == .None && equal
			}
			if boolean_scalar {
				if op == .Add || op == .Sub || op == .Mul || op == .Quo || op == .Rem {
					emit_compound_domain(state, point, op)
				}
				return .None
			}
		}
		kind := array_element_kind(artifact, elem)
		if side.type != 0 && (kind == .String || kind == .Pointer || kind == .Struct) {
			leaf, leaf_ok := array_leaf_type(artifact, elem)
			if leaf_ok {
				equal, equal_error := types_equal(artifact, leaf, side.type)
				if equal_error == .None && equal {
					if kind == .String && op == .Add {
						emit_nonconstant_concat(state, point, false)
					} else {
						emit_compound_domain(state, point, op)
					}
					return .None
				}
			}
		}
		if side.type != 0 && (kind == .Integer || kind == .Float || kind == .Enum || kind == .Bit_Set) {
			leaf, leaf_ok := array_leaf_type(artifact, elem)
			if leaf_ok {
				equal, equal_error := types_equal(artifact, leaf, side.type)
				if equal_error == .None && equal {
					if (kind != .Integer && op == .Rem) || (kind == .Float && (op == .Bit_And || op == .Bit_Or)) {
						emit_compound_domain(state, point, op)
					} else if kind == .Bit_Set && (op == .Mul || op == .Quo) {
						emit_compound_bit_set_operator(state, point, op)
					}
					return .None
				}
			}
		}
	}
	if side.type != 0 {
		if elementwise_shapes_equal(artifact, goal, side.type) {
			boolean_array := false
			if !is_matrix {
				elem, elem_ok := elementwise_elem(artifact, goal)
				if !elem_ok {return .Invalid_Type}
				kind := array_element_kind(artifact, elem)
				boolean_array = kind == .Boolean
				if op == .Rem && (boolean_array || kind == .Float || kind == .Enum || kind == .Bit_Set || kind == .String || kind == .Pointer || kind == .Struct) {
					emit_compound_domain(state, point, op)
					return .None
				}
				if (op == .Add || op == .Sub || op == .Mul || op == .Quo) && (boolean_array || kind == .Pointer || kind == .Struct || (kind == .String && op != .Add)) {
					emit_compound_domain(state, point, op)
					return .None
				}
				if kind == .String && op == .Add {
					emit_nonconstant_concat(state, point, false)
					return .None
				}
				if kind == .Bit_Set && (op == .Mul || op == .Quo) {
					emit_compound_bit_set_operator(state, point, op)
					return .None
				}
			}
			if op == .Bit_And || op == .Bit_Or {
				elem, elem_ok := elementwise_elem(artifact, goal)
				if !elem_ok {
					return .Invalid_Type
				}
				allowed := matrix_integer_elem(artifact, elem)
				if !is_matrix {
					kind := array_element_kind(artifact, elem)
					allowed = kind == .Integer || kind == .Boolean || kind == .Enum || kind == .Bit_Set
				}
				if !allowed {
					emit_matrix_assign_integers(state, point, assign_op_text(op))
					return .None
				}
			}
			return .None
		}
		if is_matrix || elementwise_is_matrix(artifact, side.type) {
			goal_side := Side{type = goal}
			emit_matrix_assign_mismatch(state, point, target_name, assign_op_text(op), assign_source_name(artifact, goal_side, description, scratch), assign_source_name(artifact, side, description, scratch))
			return .None
		}
		statement: [128]u8
		spelled, spelled_ok := compound_spelling(target_name, op, value.spelling, statement[:])
		if !spelled_ok {
			state.exhausted = true
			return .None
		}
		emit_compound_array_mismatch(state, point, spelled, assign_source_name(artifact, Side{type = goal}, description, scratch), assign_source_name(artifact, side, description, scratch))
		return .None
	}
	if !convert_declare_value(artifact, data, goal, goal_spelling, side, value, .Assignment, {}, true, description, scratch, state) {
		return .None
	}
	if !is_matrix && side.class == .Untyped_String {
		elem, elem_ok := elementwise_elem(artifact, goal)
		if !elem_ok {return .Invalid_Type}
		if array_element_kind(artifact, elem) == .String {
			if op == .Add {
				emit_nonconstant_concat(state, point, false)
			} else {
				emit_compound_domain(state, point, op)
			}
			return .None
		}
	}
	if !is_matrix && op == .Rem {
		elem, elem_ok := elementwise_elem(artifact, goal)
		if !elem_ok {return .Invalid_Type}
		if array_element_kind(artifact, elem) == .Float {
			emit_compound_domain(state, point, op)
			return .None
		}
	}
	if op == .Bit_And || op == .Bit_Or {
		elem, elem_ok := elementwise_elem(artifact, goal)
		if !elem_ok {
			return .Invalid_Type
		}
		if !matrix_integer_elem(artifact, elem) {
			emit_matrix_assign_integers(state, point, assign_op_text(op))
			return .None
		}
	}
	return .None
}

@(private="package")
emit_compound_bit_set_operator :: proc(state: ^name_check_state, point: source.Span, op: Assign_Op) {
	message, ok := compose_message(state, "Operator '", assign_op_text(op), "' is not allowed with bit sets")
	if !ok {state.exhausted = true; return}
	append_message(state, diagnostic.Message{"SEM016", .Error, point, message, nil, nil, "Use an operator the target type supports."})
}

// Whether two compound-assignment shapes fit: matrices compare
// structurally through distinct wrappers while arrays keep
// nominal identity.
@(private="package", require_results)
elementwise_shapes_equal :: proc(artifact: Artifact, goal, side: Type_ID) -> bool {
	if _, _, _, ok := matrix_shape(artifact, goal); ok {
		return matrix_shapes_equal(artifact, goal, side)
	}
	equal, equal_error := types_equal(artifact, side, goal)
	if equal_error != .None {
		return false
	}
	return equal
}

// Whether one type is a matrix through distinct wrappers.
@(private="package", require_results)
elementwise_is_matrix :: proc(artifact: Artifact, id: Type_ID) -> bool {
	_, _, _, ok := matrix_shape(artifact, id)
	return ok
}

// Answers one element-wise goal's element type.
@(private="package", require_results)
elementwise_elem :: proc(artifact: Artifact, goal: Type_ID) -> (elem: Type_ID, ok: bool) {
	_, _, element, mok := matrix_shape(artifact, goal)
	if mok {
		return element, true
	}
	count, array_elem, aok := array_shape(artifact, goal)
	_ = count
	if aok {
		return array_elem, true
	}
	return 0, false
}

@(private="package")
emit_matrix_assign_operator :: proc(state: ^name_check_state, point: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is not allowed with matrix types")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, point, message, nil, nil, "Use an operator the target type supports."})
}

@(private="package")
emit_matrix_assign_integers :: proc(state: ^name_check_state, point: source.Span, symbol: string) {
	message, message_ok := compose_message(state, "Operator '", symbol, "' is only allowed with integers, booleans, or bit sets")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, point, message, nil, nil, "Use an operator the target type supports."})
}

@(private="package")
emit_matrix_assign_mismatch :: proc(state: ^name_check_state, point: source.Span, target, symbol, lhs_name, rhs_name: string) {
	message, message_ok := compose_assign_matrix_mismatch(state, target, symbol, lhs_name, rhs_name)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, point, message, nil, nil, "Convert one side to the other's type explicitly."})
}

@(private="package")
emit_compound_array_mismatch :: proc(state: ^name_check_state, point: source.Span, spelled, lhs_name, rhs_name: string) {
	message, message_ok := compose_compound_array_mismatch(state, spelled, lhs_name, rhs_name)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, point, message, nil, nil, "Convert one side to the other's type explicitly."})
}

@(private="package", require_results)
compose_compound_array_mismatch :: proc(state: ^name_check_state, spelled, lhs_name, rhs_name: string) -> (string, bool) {
	before := "Mismatched types in binary expression '"
	middle := "' : '"
	between := "' vs '"
	after := "'"
	need := len(before) + len(spelled) + len(middle) + len(lhs_name) + len(between) + len(rhs_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], spelled)
	at += len(spelled)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], lhs_name)
	at += len(lhs_name)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], rhs_name)
	at += len(rhs_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
compose_assign_matrix_mismatch :: proc(state: ^name_check_state, target, symbol, lhs_name, rhs_name: string) -> (string, bool) {
	before := "Mismatched types in binary matrix expression '"
	middle := "' for operator '"
	between := "' : '"
	and := "' vs '"
	after := "'"
	need := len(before) + len(target) + len(middle) + len(symbol) + len(between) + len(lhs_name) + len(and) + len(rhs_name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], target)
	at += len(target)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], symbol)
	at += len(symbol)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], lhs_name)
	at += len(lhs_name)
	copy(state.text[at:], and)
	at += len(and)
	copy(state.text[at:], rhs_name)
	at += len(rhs_name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Whether a compound operator applies to a goal domain. Integers take
// every compound operator; floats take the arithmetic four; strings
// take only addition; booleans and bit sets take the bitwise two.
@(private="package", require_results)
compound_domain_ok :: proc "contextless" (kind: Type_Kind, op: Assign_Op) -> bool {
	switch kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return false
	case .Integer:
		return op != .None && op != .Invalid
	case .Float:
		switch op {
		case .Add, .Sub, .Mul, .Quo:
			return true
		case .None, .Invalid, .Rem, .Shl, .Shr, .Bit_And, .Bit_Or:
			return false
		}
	case .String:
		return op == .Add
	case .Boolean, .Bit_Set:
		return op == .Bit_And || op == .Bit_Or
	case .Invalid, .Void, .Alias, .Distinct, .Poly, .Pointer, .Multi_Pointer, .Slice, .Array, .Map, .Matrix, .Struct, .Union, .Enum, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return false
	}
	return false
}

// Default type of an inferred value: the operand's own type when
// typed, otherwise the untyped defaults.
@(private="package", require_results)
infer_default_type :: proc(artifact: Artifact, side: Side) -> (Type_ID, Error) {
	if side.type != 0 {
		return side.type, .None
	}
	switch side.class {
	case .Untyped_Int:
		return artifact_integer(artifact, true, 0)
	case .Untyped_Float:
		return artifact_float(artifact, 64)
	case .Untyped_Bool:
		return artifact_type(artifact, .Boolean)
	case .Untyped_String:
		return artifact_type(artifact, .String)
	case .Integer, .Float, .Bool, .Enum, .String, .Bit_Set, .Other, .Invalid, .Untyped_Nil:
		return 0, .Invalid_Value
	}
	return 0, .Invalid_Value
}

// Compound spelling with the trailing `=`.
@(private="package", require_results)
assign_op_text :: proc "contextless" (op: Assign_Op) -> string {
	switch op {
	case .Add:
		return "+="
	case .Sub:
		return "-="
	case .Mul:
		return "*="
	case .Quo:
		return "/="
	case .Rem:
		return "%="
	case .Shl:
		return "<<="
	case .Shr:
		return ">>="
	case .Bit_And:
		return "&="
	case .Bit_Or:
		return "|="
	case .None, .Invalid:
		return ""
	}
	return ""
}

// SEM016 emitters: declaration and assignment violations.
@(private="package")
emit_count_mismatch :: proc(state: ^name_check_state, span: source.Span, names, values: int) {
	named_digits: [32]u8
	valued_digits: [32]u8
	message, message_ok := compose_count_mismatch(state, render_u64(u64(names), named_digits[:]), render_u64(u64(values), valued_digits[:]))
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Match the number of names and values."})
}

@(private="package", require_results)
compose_count_mismatch :: proc(state: ^name_check_state, names, values: string) -> (string, bool) {
	before := "Assignment count mismatch '"
	middle := "' = '"
	after := "'"
	need := len(before) + len(names) + len(middle) + len(values) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], names)
	at += len(names)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], values)
	at += len(values)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_missing_expression :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Missing expression for '", name, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Provide a value for every name."})
}

@(private="package")
emit_assign_value :: proc(state: ^name_check_state, span: source.Span, spelling, source, goal: string, site: Declare_Site, note: string, scratch: mem.Allocator) {
	tail := " in assignment"
	switch site {
	case .Variable:
		tail = " in a variable declaration"
	case .Constant:
		tail = " in a constant declaration"
	case .Assignment:
		tail = " in assignment"
	case .Or_Else:
		tail = " in or_else"
	}
	message, message_ok := compose_assign_value(state, spelling, source, goal, tail)
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if len(note) > 0 {
		owned, own_ok := own_note(note, scratch)
		if !own_ok {
			state.exhausted = true
			return
		}
		notes = owned
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, notes, "Convert the value to the target type explicitly."})
}

@(private="package", require_results)
compose_assign_value :: proc(state: ^name_check_state, value, source, spelling, tail: string) -> (string, bool) {
	before := "Cannot assign value '"
	middle := "' of type '"
	between := "' to '"
	need := len(before) + len(value) + len(middle) + len(source) + len(between) + len(spelling) + len(tail) + 1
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
	state.text[at] = '\''
	at += 1
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// The name-site note for identifier values in typed constant
// declarations, reported at the declared name before the value
// diagnostic.
@(private="package")
emit_const_assign :: proc(state: ^name_check_state, span: source.Span, name, source, goal: string) {
	message, message_ok := compose_const_assign(state, name, source, goal)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Convert the value to the target type explicitly."})
}

@(private="package", require_results)
compose_const_assign :: proc(state: ^name_check_state, name, source, goal: string) -> (string, bool) {
	before := "Cannot assign '"
	middle := "' of type '"
	between := "' to '"
	after := "'"
	need := len(before) + len(name) + len(middle) + len(source) + len(between) + len(goal) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], goal)
	at += len(goal)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_declare_enum :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source: string, notes: []string) {
	message, message_ok := compose_convert(state, spelling, goal, source)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, notes, "Convert the value to the target type explicitly."})
}

@(private="package")
emit_declare_convert :: proc(state: ^name_check_state, span: source.Span, spelling, goal, source, folded: string, suggest_false: bool) {
	message, message_ok := compose_got_convert_with_bool_hint(state, spelling, goal, source, folded, suggest_false)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Convert the value to the target type explicitly."})
}

@(private="package", require_results)
compose_got_convert_with_bool_hint :: proc(state: ^name_check_state, spelling, goal, source, folded: string, suggest_false: bool) -> (string, bool) {
	message, ok := compose_got_convert(state, spelling, goal, source, folded)
	if ok && suggest_false {
		message, ok = compose_message(state, message, " - Did you want 'false'?", "")
	}
	return message, ok
}

// Shared across value positions: the `got` shape quotes the source
// spelling first and places the folded constant after `got`.
@(private="package", require_results)
compose_got_convert :: proc(state: ^name_check_state, value, goal, source, folded: string) -> (string, bool) {
	before := "Cannot convert '"
	middle := "' to '"
	between := "' from '"
	tail := "', got "
	need := len(before) + len(value) + len(middle) + len(goal) + len(between) + len(source) + len(tail) + len(folded)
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
	copy(state.text[at:], goal)
	at += len(goal)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], source)
	at += len(source)
	copy(state.text[at:], tail)
	at += len(tail)
	copy(state.text[at:], folded)
	at += len(folded)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_truncated_value :: proc(state: ^name_check_state, span: source.Span, spelling, goal, shown: string) {
	message, message_ok := compose_truncated_value(state, spelling, goal, shown)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Provide a whole value for the target type."})
}

@(private="package", require_results)
compose_truncated_value :: proc(state: ^name_check_state, spelling, goal, shown: string) -> (string, bool) {
	before := "'"
	middle := "' truncated to '"
	tail := "', got "
	need := len(before) + len(spelling) + len(middle) + len(goal) + len(tail) + len(shown)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], goal)
	at += len(goal)
	copy(state.text[at:], tail)
	at += len(tail)
	copy(state.text[at:], shown)
	at += len(shown)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Integer overflow of an untyped constant toward an integer goal:
// the numeric shape with the violated bound. The reference always
// words the detail as the maximum, even when the minimum bound is
// the violated one, except a negative value toward an unsigned
// goal, which takes the negative note with the wrapped suggestion
// when it sits below the maximum instead.
@(private="package")
emit_numeric_overflow :: proc(state: ^name_check_state, span: source.Span, value: Declare_Value, goal: string, signed: bool, bits: u16, scratch: mem.Allocator) {
	first := declare_folded(value)
	if !signed && is_negative(first) {
		emit_negative_overflow(state, span, first, value.spelling, goal, bits, scratch)
		return
	}
	head, head_ok := compose_numeric_head(state, first, value.spelling, goal)
	digits: [32]u8
	bound, bound_ok := render_int_bound(signed, bits, is_negative(first), digits[:])
	note, note_ok := compose_numeric_bound_note(state, goal, bound)
	notes, notes_ok := own_note(note, scratch)
	if !head_ok || !bound_ok || !note_ok || !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, head, nil, notes, "Pick a value the target type can represent."})
}

// Negative constant toward an unsigned goal: the numeric head
// with the negative note, plus the wrapped `~T(N)` suggestion
// from the shared complement rule when the magnitude sits below
// the maximum. Continuation lines travel in notes so structured
// renderers can join them verbatim.
@(private="package")
emit_negative_overflow :: proc(state: ^name_check_state, span: source.Span, first, spelling, goal: string, bits: u16, scratch: mem.Allocator) {
	head, head_ok := compose_numeric_head(state, first, spelling, goal)
	negative, negative_ok := compose_message(state, "\tA negative value cannot be represented by the unsigned integer type '", goal, "'")
	if !head_ok || !negative_ok {
		state.exhausted = true
		return
	}
	complement: [32]u8
	if suggest, suggest_ok := cast_complement_text(first[1:], bits, complement[:]); suggest_ok {
		parens, parens_ok := compose_message(state, "(", suggest, ")")
		hint, hint_ok := compose_message(state, "\tSuggestion: ~", goal, parens)
		if !parens_ok || !hint_ok {
			state.exhausted = true
			return
		}
		notes, notes_ok := own_notes(negative, hint, scratch)
		if !notes_ok {
			state.exhausted = true
			return
		}
		append_message(state, diagnostic.Message{"SEM016", .Error, span, head, nil, notes, "Pick a value the target type can represent."})
		return
	}
	notes, notes_ok := own_note(negative, scratch)
	if !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, head, nil, notes, "Pick a value the target type can represent."})
}

@(private="package", require_results)
is_negative :: proc "contextless" (text: string) -> bool {
	return len(text) > 0 && text[0] == '-'
}

// Renders the violated integer bound: the minimum for negative
// values, otherwise the maximum. A zero width means the platform
// integer, rendered at 64 bits. Digits render into the caller's
// buffer, which must outlive the composition; the buffer needs room
// for a leading minus plus 20 magnitude digits.
@(private="package", require_results)
render_int_bound :: proc(signed: bool, bits: u16, minimum: bool, digits: []u8) -> (string, bool) {
	width := bits
	if width == 0 || width == UINTPTR_BITS {
		width = 64
	}
	if width > 64 {
		return "", false
	}
	if minimum {
		if !signed {
			return render_u64(0, digits), true
		}
		if len(digits) < 2 {
			return "", false
		}
		magnitude := u64(1) << (width - 1)
		text := render_u64(magnitude, digits[1:])
		if len(text) == 0 {
			return "", false
		}
		digits[0] = '-'
		return string(digits[:len(text) + 1]), true
	}
	if !signed && width == 64 {
		return render_u64(max(u64), digits), true
	}
	maximum := (u64(1) << width) - 1
	if signed {
		maximum = (u64(1) << (width - 1)) - 1
	}
	return render_u64(maximum, digits), true
}

@(private="package", require_results)
compose_numeric_head :: proc(state: ^name_check_state, first, spelling, goal: string) -> (string, bool) {
	before := "Cannot convert numeric value '"
	middle := "' from '"
	between := "' to '"
	after := "' from 'untyped integer'"
	need := len(before) + len(first) + len(middle) + len(spelling) + len(between) + len(goal) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], first)
	at += len(first)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], between)
	at += len(between)
	copy(state.text[at:], goal)
	at += len(goal)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package", require_results)
compose_numeric_bound_note :: proc(state: ^name_check_state, goal, bound: string) -> (string, bool) {
	tail, tail_ok := compose_message(state, "' is '", bound, "'")
	head, head_ok := compose_message(state, "The maximum value that can be represented by '", goal, tail)
	line, line_ok := compose_message(state, "\t", head, "")
	if !tail_ok || !head_ok || !line_ok {
		return "", false
	}
	return line, true
}

// Reports a union conversion failure: the conversion head with the
// union spelling, then the ambiguous or only-accepts tail with one
// quoted variant line in declaration order. Continuation lines travel
// in notes so structured renderers can join them verbatim.
@(private="package")
emit_declare_union :: proc(state: ^name_check_state, span: source.Span, value_spelling, goal_spelling, source: string, variants: []Type_ID, ambiguous: bool, artifact: Artifact, description: target.Description, scratch: mem.Allocator) {
	head, head_ok := compose_convert(state, value_spelling, goal_spelling, source)
	if !head_ok {
		state.exhausted = true
		return
	}
	notes, notes_ok := compose_union_notes(state, goal_spelling, variants, ambiguous, artifact, description, scratch)
	if !notes_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, head, nil, notes, "Convert the value to the target type explicitly."})
}

// Builds one union tail: the ambiguous or only-accepts header plus
// one tabbed quoted variant line in declaration order.
// Scratch-owned; lives as long as the caller's diagnostics.
@(private="package", require_results)
compose_union_notes :: proc(state: ^name_check_state, goal_spelling: string, variants: []Type_ID, ambiguous: bool, artifact: Artifact, description: target.Description, scratch: mem.Allocator) -> (notes: []string, ok: bool) {
	spellings := make([]string, len(variants), scratch)
	if len(variants) > 0 && spellings == nil {
		return nil, false
	}
	for variant, i in variants {
		spellings[i] = target_spelling(artifact, variant, description)
	}
	header, header_ok := compose_union_header(state, goal_spelling, ambiguous)
	if !header_ok {
		return nil, false
	}
	list, list_ok := compose_union_list(state, spellings)
	if !list_ok {
		return nil, false
	}
	out := make([dynamic]string, 0, 2, scratch)
	if out == nil {
		return nil, false
	}
	append(&out, header)
	append(&out, list)
	return out[:], true
}

// Renders one union tail header: the ambiguous prompt or the
// only-accepts line, quoting the union spelling in both.
@(private="package", require_results)
compose_union_header :: proc(state: ^name_check_state, goal: string, ambiguous: bool) -> (string, bool) {
	if ambiguous {
		return compose_message(state, "Ambiguous type conversion to '", goal, "', which variant did you mean:")
	}
	return compose_message(state, "'", goal, "' is a union which only accepts the following types:")
}

// Renders one union tail variant line: a tab followed by quoted
// spellings joined with `or`, comma-separated past two members.
@(private="package", require_results)
compose_union_list :: proc(state: ^name_check_state, spellings: []string) -> (string, bool) {
	need := 1
	for spelling, i in spellings {
		need += len(spelling) + 2
		if i == len(spellings) - 1 {
			continue
		}
		if len(spellings) > 2 {
			need += 5
		} else {
			need += 4
		}
	}
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	state.text[at] = '\t'
	at += 1
	for spelling, i in spellings {
		state.text[at] = '\''
		at += 1
		copy(state.text[at:], spelling)
		at += len(spelling)
		state.text[at] = '\''
		at += 1
		if i == len(spellings) - 1 {
			continue
		}
		if len(spellings) > 2 {
			copy(state.text[at:], ", ")
			at += 2
		} else {
			copy(state.text[at:], " ")
			at += 1
		}
		copy(state.text[at:], "or ")
		at += 3
	}
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports `nil` where no type guides it: the reference rejects the
// declaration at the name point instead of inferring from `nil`.
@(private="package")
emit_untyped_nil :: proc(state: ^name_check_state, span: source.Span) {
	point := source.Span{span.file, span.start, span.start}
	message, message_ok := compose_message(state, "Invalid use of untyped nil in variable declaration", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM025", .Error, point, message, nil, nil, "Give the declaration a typed value instead of nil."})
}

@(private="package")
emit_const_value :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "'", spelling, "' is not a compile-time known constant")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use a compile-time known constant."})
}

@(private="package")
emit_invalid_decl :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Invalid declaration value '", spelling, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Give the declaration a valid value."})
}

// Reports one invalid-type declaration value: the driver evaluated
// a type where a value belongs, so conversion never runs and the
// name keeps its declared type. Inferred declarations also carry
// the inference note naming the variable, matching the reference;
// annotated and constant declarations never do.
@(private="package")
emit_invalid_type_decl :: proc(state: ^name_check_state, span: source.Span, rendered, name: string, infer_note: bool, scratch: mem.Allocator) {
	message, message_ok := compose_invalid_type_decl(state, rendered, name)
	if !message_ok {
		state.exhausted = true
		return
	}
	notes: []string
	if infer_note && len(name) > 0 {
		note, note_ok := compose_message(state, "\tThe type of the variable '", name, "' cannot be inferred as a type and does not have a default type")
		if !note_ok {
			state.exhausted = true
			return
		}
		owned, own_ok := own_note(note, scratch)
		if !own_ok {
			state.exhausted = true
			return
		}
		notes = owned
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, notes, "Use a value instead of a type."})
}

@(private="package", require_results)
compose_invalid_type_decl :: proc(state: ^name_check_state, rendered, name: string) -> (string, bool) {
	before := "Cannot assign a type '"
	middle := "' to variable '"
	after := "'"
	need := len(before) + len(rendered) + len(middle) + len(name) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], rendered)
	at += len(rendered)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports one invalid-type assignment value with the assignment
// tail instead of the declaration one.
@(private="package")
emit_invalid_type_assign :: proc(state: ^name_check_state, span: source.Span, rendered: string) {
	message, message_ok := compose_message(state, "Cannot assign '", rendered, "', a type, to assignment")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use a value instead of a type."})
}

@(private="package")
emit_compound_type_value :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, ok := compose_message(state, "'", spelling, "' is not an expression but a type, in this context it is ambiguous")
	if !ok { state.exhausted = true; return }
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use a value instead of a type."})
}

// Reports a type used as an expression where its interpretation is ambiguous.
@(require_results)
check_ambiguous_type_value :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_compound_type_value(&state, span, spelling)
	return drained(&state)
}

// Reports a type used as a constant initializer after an invalid annotation.
@(require_results)
check_constant_type_value :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, ok := compose_message(&state, "Cannot assign '", spelling, "', a type, to a constant declaration")
	if !ok { state.exhausted = true; return drained(&state) }
	append_message(&state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use a value instead of a type."})
	return drained(&state)
}

// Reports assignment to a procedure parameter with the selected suggestion.
@(require_results)
check_assign_parameter :: proc(name, target: string, span: source.Span, shadow: bool, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Cannot assign to '", target, "' which is a procedure parameter")
	note: string
	note_ok: bool
	if shadow {
		prefix, prefix_ok := compose_message(&state, "\tSuggestion: Did you mean to shadow it? '", name, " := ")
		if !prefix_ok { state.exhausted = true; return drained(&state) }
		note, note_ok = compose_message(&state, prefix, name, "'?")
	} else {
		note, note_ok = compose_message(&state, "\tSuggestion: Did you mean to pass '", name, "' by pointer?")
	}
	if !message_ok || !note_ok { state.exhausted = true; return drained(&state) }
	notes, own_ok := own_note(note, scratch)
	if !own_ok { state.exhausted = true; return drained(&state) }
	point := source.Span{span.file, span.start, span.start}
	append_message(&state, diagnostic.Message{"SEM016", .Error, point, message, nil, notes, "Pass the parameter by pointer or introduce a local variable."})
	return drained(&state)
}

@(private="package")
emit_immutable :: proc(state: ^name_check_state, span: source.Span, name: string) {
	message, message_ok := compose_message(state, "Cannot assign to '", name, "'")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Declare the target mutable to assign to it."})
}

// Reports a compound assignment to `_`: the blank discards and is
// never a value. Shares the blank-use rule with value uses under
// SEM025.
@(private="package")
emit_blank_target :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "'_' cannot be used as a value", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM025", .Error, span, message, nil, nil, "Name a declared value instead of '_'."})
}

// Reports untyped `nil` assigned to `_`: with no goal type the nil
// has nothing to convert toward. Assignment violations report
// SEM016.
@(private="package")
emit_blank_nil :: proc(state: ^name_check_state, span: source.Span) {
	message, message_ok := compose_message(state, "Use of untyped nil in assignment to '_' identifier", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Give the assignment a typed value instead of nil."})
}

@(private="package")
emit_compound_arity :: proc(state: ^name_check_state, span: source.Span, spelling: string) {
	message, message_ok := compose_message(state, "Assignment operator '", spelling, "' requires single-valued operands")
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Assign one value to one target."})
}

// Zero-width point at the start of one span for operator-shaped
// findings that locate the operator rather than an operand.
@(private="package", require_results)
point_at :: proc "contextless" (span: source.Span) -> source.Span {
	return source.Span{span.file, span.start, span.start}
}

// Written spelling of one compound statement for diagnostics:
// the target, the operator, and the value separated by spaces.
// The caller supplies scratch storage; anything overfull fails
// closed so the caller stays silent instead of guessing.
@(private="package", require_results)
compound_spelling :: proc(target_name: string, op: Assign_Op, value_spelling: string, out: []u8) -> (string, bool) {
	operator := assign_op_text(op)
	need := len(target_name) + 1 + len(operator) + 1 + len(value_spelling)
	if need > len(out) {
		return "", false
	}
	at := copy(out, target_name)
	at += copy(out[at:], " ")
	at += copy(out[at:], operator)
	at += copy(out[at:], " ")
	at += copy(out[at:], value_spelling)
	return string(out[:at]), true
}

// Reports one compound assignment onto an `any` target whose
// value is nil or typed: the binary mismatch shape naming the
// written statement with the `any` goal and the value domain at
// a point at the operator. Anything unconstructible fails closed
// so the caller stays silent instead of guessing.
@(private="package")
emit_compound_any_mismatch :: proc(state: ^name_check_state, point: source.Span, spelling, rhs: string) {
	message, message_ok := compose_compound_any_mismatch(state, spelling, rhs)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM009", .Error, point, message, nil, nil, "Convert one side to the other's type explicitly."})
}

@(private="package", require_results)
compose_compound_any_mismatch :: proc(state: ^name_check_state, spelling, rhs: string) -> (string, bool) {
	before := "Mismatched types in binary expression '"
	middle := "' : 'any' vs '"
	after := "'"
	need := len(before) + len(spelling) + len(middle) + len(rhs) + len(after)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], spelling)
	at += len(spelling)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], rhs)
	at += len(rhs)
	copy(state.text[at:], after)
	at += len(after)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

@(private="package")
emit_compound_domain :: proc(state: ^name_check_state, span: source.Span, op: Assign_Op) {
	tail := "numeric expressions"
	switch op {
	case .Rem, .Shl, .Shr:
		tail = "integers"
	case .Bit_And, .Bit_Or:
		tail = "integers, booleans, or bit sets"
	case .Add, .Sub, .Mul, .Quo, .None, .Invalid:
		tail = "numeric expressions"
	}
	message, message_ok := compose_compound_domain(state, assign_op_text(op), tail)
	if !message_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM016", .Error, span, message, nil, nil, "Use an operator the target type supports."})
}

@(private="package", require_results)
compose_compound_domain :: proc(state: ^name_check_state, op, tail: string) -> (string, bool) {
	before := "Operator '"
	middle := "' is only allowed with "
	need := len(before) + len(op) + len(middle) + len(tail)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], before)
	at += len(before)
	copy(state.text[at:], op)
	at += len(op)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}
