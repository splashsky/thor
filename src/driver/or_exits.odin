package driver

import "core:mem"

import "../source"
import "../syntax"
import "../semantic"

// Optional-result exit checking: `or_else`, `or_return`,
// `or_break`, and `or_continue` validate their optional-ok
// operands and their construct context, answering the first
// result type for value positions. Statements never diverge on
// these forms: the false branch exits while the true edge carries
// on, so completion sees them as plain code. Written spellings
// never establish roots, retention, or removal permission.

// One or-exit operand classification for the evaluator.
Or_Operand_Status :: enum {
	Ok,
	Reported,
	Invalid_Optional,
	Untyped_Boolean,
	Single_Value,
	Deferred,
	Poisoned,
	Invalid_Nil,
	Invalid_Cast,
	Failed,
}

// Splits one or-exit node into operand, operator, and remainder
// (fallback for `or_else`, label for `or_branch`, none for
// `or_return`) with the operator text.
@(private="package")
check_or_parts :: proc(state: ^Check_State, id: syntax.Node_ID) -> (operand, operator, extra: syntax.Node_ID, op: string, ok: bool) {
	node, node_ok := check_at(state.active, id)
	if !node_ok {
		return 0, 0, 0, "", false
	}
	kind := node.kind
	if kind != .Or_Else_Expression && kind != .Or_Return_Expression && kind != .Or_Branch_Expression {
		return 0, 0, 0, "", false
	}
	kids: [4]syntax.Node_ID
	count := check_children(state.active, id, kids[:])
	if count < 0 {
		return 0, 0, 0, "", false
	}
	for i := 0; i < count; i += 1 {
		child, child_ok := check_at(state.active, kids[i])
		if !child_ok {
			return 0, 0, 0, "", false
		}
		if child.kind == .Operator {
			if operator != 0 {
				return 0, 0, 0, "", false
			}
			operator = kids[i]
		} else if operand == 0 {
			operand = kids[i]
		} else if extra == 0 {
			extra = kids[i]
		} else {
			return 0, 0, 0, "", false
		}
	}
	if operand == 0 || operator == 0 {
		return 0, 0, 0, "", false
	}
	if kind == .Or_Return_Expression && extra != 0 {
		return 0, 0, 0, "", false
	}
	if kind == .Or_Else_Expression && extra == 0 {
		return 0, 0, 0, "", false
	}
	op_node, op_ok := check_at(state.active, operator)
	if !op_ok {
		return 0, 0, 0, "", false
	}
	text, text_ok := check_node_text(state, op_node)
	if !text_ok {
		return 0, 0, 0, "", false
	}
	return operand, operator, extra, text, true
}

// Spells one or-exit operand type for the optional-ok diagnostic:
// nominal renderings where they exist, untyped domain words for
// constants, and the written spelling as a last resort.
@(private="package")
check_or_got_spelling :: proc(state: ^Check_State, value: Check_Value, scratch: mem.Allocator) -> string {
	if value.operand.type != 0 {
		if rendered, rendered_ok := semantic.render_member_type(state.artifact, value.operand.type, state.description, scratch); rendered_ok && len(rendered) > 0 {
			return rendered
		}
		return value.spelling
	}
	if value.operand.constant != 0 {
		if info, info_error := semantic.constant_info(state.artifact, value.operand.constant); info_error == .None {
			#partial switch info.kind {
			case .Integer:
				return "untyped integer"
			case .Rational, .Float_Bits:
				return "untyped float"
			case .Boolean:
				return "untyped bool"
			case .String:
				return "untyped string"
			}
		}
	}
	return value.spelling
}

// Evaluates one or-exit operand to its result pair. Deferred and
// poisoned values pass through; void calls report the void-use
// shape; single values and rejected pairs report the optional-ok
// shape; uncountable shapes stay silent.
@(private="package")
check_or_operand :: proc(state: ^Check_State, operand: syntax.Node_ID, op: string, bool_only: bool, scratch: mem.Allocator) -> (first, last: semantic.Type_ID, status: Or_Operand_Status) {
	node, node_ok := check_at(state.active, operand)
	if !node_ok {
		return 0, 0, .Failed
	}
	value := check_eval(state, operand, scratch)
	if state.error != .None {
		return 0, 0, .Failed
	}
	if !value.ok {
		return 0, 0, .Failed
	}
	if value.deferred {
		return 0, 0, .Deferred
	}
	if value.invalid_nil_operand || check_untyped_nil_constant(state, value.operand) {
		return 0, 0, .Invalid_Nil
	}
	if value.invalid_cast_type {
		return 0, 0, .Invalid_Cast
	}
	if value.poisoned || value.gated {
		return 0, 0, .Poisoned
	}
	if value.is_nil {
		found, optional_error := semantic.check_or_optional(op, node.span, "untyped nil", state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, optional_error) {return 0, 0, .Failed}
		return 0, 0, .Invalid_Optional
	}
	if value.call_proc == 0 {
		if op == "or_else" && value.operand.boolean_result {
			return 0, 0, .Untyped_Boolean
		}
		if op == "or_else" && value.operand.type == 0 && value.operand.constant != 0 {
			if info, info_error := semantic.constant_info(state.artifact, value.operand.constant); info_error == .None && info.kind == .Boolean {
				return 0, 0, .Untyped_Boolean
			}
		}
		// Lone boolean/pointer `or_else` operands take the
		// statement form: they yield no value where one is
		// required. Every other single reports the optional-ok
		// shape, including for the control exits.
		if op == "or_else" && value.operand.type != 0 {
			canonical, canonical_error := semantic.type_identity(state.artifact, value.operand.type)
			if canonical_error == .None && canonical != 0 {
				for canonical != 0 {
					info, info_error := semantic.type_info(state.artifact, canonical)
					if info_error != .None {state.error = .Artifact_Failure; return 0, 0, .Failed}
					if info.kind == .Distinct {
						canonical, canonical_error = semantic.type_identity(state.artifact, info.elem_a)
						if canonical_error != .None {state.error = .Artifact_Failure; return 0, 0, .Failed}
						continue
					}
					#partial switch info.kind {
					case .Boolean, .Pointer, .Multi_Pointer, .Raw_Pointer, .CString, .Slice, .Map, .Proc, .Any, .Typeid, .Enum, .Bit_Set:
						return value.operand.type, 0, .Single_Value
					}
					break
				}
			} else if canonical_error != .None {
				state.error = .Artifact_Failure
				return 0, 0, .Failed
			}
		}
		got := check_or_got_spelling(state, value, scratch)
		if state.error != .None {
			return 0, 0, .Failed
		}
		found, optional_error := semantic.check_or_optional(op, node.span, got, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, optional_error) {
			return 0, 0, .Failed
		}
		return 0, 0, .Invalid_Optional
	}
	count, count_ok := check_call_result_count(state, value.call_proc)
	if !count_ok {
		return 0, 0, .Failed
	}
	if count == 0 {
		if value.call_binding_failed {
			return 0, 0, .Reported
		}
		if !check_report_void_use(state, node.span, value.spelling) {
			return 0, 0, .Failed
		}
		return 0, 0, .Reported
	}
	if count == 1 {
		types: [1]semantic.Type_ID
		filled, fill_error := semantic.proc_result_types(state.artifact, value.call_proc, types[:])
		if fill_error != .None || filled != 1 || types[0] == 0 {
			return 0, 0, .Failed
		}
		got, got_ok := semantic.render_member_type(state.artifact, types[0], state.description, scratch)
		if !got_ok || len(got) == 0 {
			return 0, 0, .Failed
		}
		found, optional_error := semantic.check_or_optional(op, node.span, got, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, optional_error) {
			return 0, 0, .Failed
		}
		return 0, 0, .Invalid_Optional
	}
	if count != 2 {
		return 0, 0, .Failed
	}
	pair_first, pair_last, class, class_error := semantic.check_or_class(state.artifact, value.call_proc, bool_only)
	if class_error == .Exhausted {
		state.error = .Capacity
		return 0, 0, .Failed
	}
	if class_error != .None {
		state.error = .Artifact_Failure
		return 0, 0, .Failed
	}
	if class == .Unknown {
		return 0, 0, .Failed
	}
	if class == .Reject {
		got, got_ok := semantic.render_member_type(state.artifact, pair_last, state.description, scratch)
		if !got_ok || len(got) == 0 {
			// The last type always renders for rejected pairs;
			// anything else keeps the silent path.
			return 0, 0, .Failed
		}
		found, optional_error := semantic.check_or_optional(op, node.span, got, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, optional_error) {
			return 0, 0, .Failed
		}
		return 0, 0, .Invalid_Optional
	}
	return pair_first, pair_last, .Ok
}

// Folds one or-operand status into a poisoned or deferred value
// for the caller. Tool failures answer unhappy.
@(private="package")
check_or_status_value :: proc(state: ^Check_State, status: Or_Operand_Status, spelling: string) -> (value: Check_Value, ok: bool) {
	#partial switch status {
	case .Deferred:
		return Check_Value{spelling = spelling, deferred = true, ok = true}, true
	case .Poisoned, .Reported, .Invalid_Optional:
		return Check_Value{spelling = spelling, poisoned = true, ok = true}, true
	case .Invalid_Nil:
		return Check_Value{spelling = spelling, poisoned = true, invalid_nil_operand = true, ok = true}, true
	case .Invalid_Cast:
		return Check_Value{spelling = spelling, poisoned = true, invalid_cast_type = true, ok = true}, true
	case .Ok, .Untyped_Boolean, .Single_Value, .Failed:
		return {}, false
	}
	return {}, false
}

// Evaluates one `or_else` expression: the operand must qualify,
// the fallback converts toward the first result type, and the
// answer carries that type. Void-call fallbacks diverge, so the
// answer notes the missing false value for statement checks.
@(private="package")
check_or_else :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator, statement: bool) -> Check_Value {
	operand, _, fallback, op, parts_ok := check_or_parts(state, id)
	if !parts_ok || op != "or_else" {
		return {ok = false}
	}
	first, _, status := check_or_operand(state, operand, op, false, scratch)
	if state.error != .None {
		return {ok = false}
	}
	if status != .Ok {
		if status == .Invalid_Optional || status == .Untyped_Boolean || status == .Single_Value {
			before := state.msg_used
			fallback_node, fallback_ok := check_at(state.active, fallback)
			if !fallback_ok {return {ok = false}}
			selector, selector_ok := check_uncontextualized_selector(state, fallback)
			if !selector_ok {return {ok = false}}
			if selector {
				return Check_Value{spelling = spelling, poisoned = true, invalid_or_fallback = status != .Invalid_Optional, leading_value_failure = status == .Invalid_Optional, leading_value_start = node.span.start, ok = true}
			}
			fallback_value := check_eval(state, fallback, scratch)
			if !fallback_value.ok || state.error != .None {return {ok = false}}
			if status != .Invalid_Optional && fallback_value.deferred {return Check_Value{spelling = spelling, deferred = true, ok = true}}
			if !fallback_value.deferred && !fallback_value.poisoned && !fallback_value.gated {
				if fallback_value.call_proc != 0 {
					count, count_ok := check_call_result_count(state, fallback_value.call_proc)
					if !count_ok {return {ok = false}}
					if count == 0 && !fallback_value.diverging && !check_gate_call_value(state, &fallback_value, fallback_node.span) {return {ok = false}}
				}
				if fallback_value.is_type {
					message, message_ok := check_pool_compose(state, "'", fallback_value.spelling, "' is not an expression but a type")
					if !message_ok || !check_report(state, fallback_node.span, "SEM010", message) {return {ok = false}}
				}
			}
			if status == .Untyped_Boolean || status == .Single_Value {
				if state.msg_used != before || fallback_value.poisoned || fallback_value.gated {
					return Check_Value{spelling = spelling, poisoned = true, invalid_or_fallback = true, ok = true}
				}
				if fallback_value.diverging {
					if statement {return Check_Value{spelling = spelling, single_or_statement = true, ok = true}}
					message, message_ok := check_pool_compose(state, "'", spelling, "' used as a value")
					if !message_ok || !check_report(state, node.span, "SEM034", message) {return {ok = false}}
					return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = true, leading_value_start = node.span.start, ok = true}
				}
				operand_node, operand_ok := check_at(state.active, operand)
				if !operand_ok {return {ok = false}}
				got := "untyped bool"
				if status == .Single_Value {
					got_ok: bool
					got, got_ok = semantic.render_member_type(state.artifact, first, state.description, scratch)
					if !got_ok || len(got) == 0 {return {ok = false}}
				}
				found, no_value_error := semantic.check_or_no_value(operand_node.span, got, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
				if !check_reported(state, found, no_value_error) {return {ok = false}}
				return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = true, leading_value_start = node.span.start, ok = true}
			}
		}
		value, value_ok := check_or_status_value(state, status, spelling)
		if !value_ok {
			return {ok = false}
		}
		if status == .Invalid_Optional {
			value.leading_value_failure, value.leading_value_start = true, node.span.start
		}
		return value
	}
	fallback_node, fallback_ok := check_at(state.active, fallback)
	if !fallback_ok {
		return {ok = false}
	}
	selector_id := offset_strip_parens(state, fallback)
	selector_node, selector_ok := check_at(state.active, selector_id)
	if !selector_ok {return {ok = false}}
	contextual_value: Check_Value
	contextual := false
	if selector_node.kind == .Implicit_Selector_Expression {
		canonical, type_error := semantic.type_identity(state.artifact, first)
		if type_error != .None || canonical == 0 {return {ok = false}}
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None {return {ok = false}}
		is_distinct := false
		for info.kind == .Distinct {
			is_distinct = true
			canonical, type_error = semantic.type_identity(state.artifact, info.elem_a)
			if type_error != .None || canonical == 0 {return {ok = false}}
			info, info_error = semantic.type_info(state.artifact, canonical)
			if info_error != .None {return {ok = false}}
		}
		invalid := false
		#partial switch info.kind {
		case .Integer, .Float, .Boolean, .String, .Pointer, .Multi_Pointer,
		     .Raw_Pointer, .CString, .Slice, .Map, .Array, .Struct,
		     .Any, .Typeid, .Proc:
			invalid = true
		case .Bit_Set:
			invalid = is_distinct
		}
		if info.kind == .Union {
			parts: [2]syntax.Node_ID
			if check_children(state.active, selector_id, parts[:]) != 2 {return {ok = false}}
			name, name_ok := check_at(state.active, parts[1])
			name_text, text_ok := check_node_text(state, name)
			if !name_ok || !text_ok {return {ok = false}}
			_, matches, select_error := semantic.implicit_union_enum_member(state.artifact, first, name_text)
			if select_error != .None {state.error = .Artifact_Failure; return {ok = false}}
			if matches == 1 {
				fallback_text, fallback_text_ok := check_node_text(state, fallback_node)
				if !fallback_text_ok {return {ok = false}}
				contextual_value = Check_Value{operand = {type = first}, spelling = fallback_text, ok = true}
				contextual = true
			} else {
				invalid = true
			}
		}
		if invalid {
			parts: [2]syntax.Node_ID
			if check_children(state.active, selector_id, parts[:]) != 2 {return {ok = false}}
			name, name_ok := check_at(state.active, parts[1])
			name_text, text_ok := check_node_text(state, name)
			got, got_ok := semantic.render_member_type(state.artifact, first, state.description, scratch)
			if info.kind == .Union {
				if nominal, nominal_ok := semantic.render_member_nominal(state.artifact, first, scratch); nominal_ok {got, got_ok = nominal, true}
			}
			if !name_ok || !text_ok || !got_ok {return {ok = false}}
			selector_text, selector_text_ok := check_pool_compose(state, ".", name_text, "")
			if !selector_text_ok {return {ok = false}}
			prefix, prefix_ok := check_pool_compose(state, "Invalid type '", got, "' for implicit selector expression '")
			if !prefix_ok {return {ok = false}}
			message, message_ok := check_pool_compose(state, prefix, selector_text, "'")
			if !message_ok || !check_report(state, name.span, "SEM010", message) {return {ok = false}}
			return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}
		}
		if info.kind == .Enum {
			parts: [2]syntax.Node_ID
			if check_children(state.active, selector_id, parts[:]) != 2 {return {ok = false}}
			name, name_ok := check_at(state.active, parts[1])
			name_text, text_ok := check_node_text(state, name)
			got, got_ok := semantic.render_member_type(state.artifact, first, state.description, scratch)
			if !name_ok || !text_ok || !got_ok {return {ok = false}}
			selected, found, select_error := semantic.check_implicit_enum_selector(state.artifact, first, got, name_text, name.span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, found, select_error) {return {ok = false}}
			if found > 0 {return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}}
			fallback_text, fallback_text_ok := check_node_text(state, fallback_node)
			if !fallback_text_ok {return {ok = false}}
			contextual_value = Check_Value{operand = selected, spelling = fallback_text, ok = true}
			contextual = true
		}
	}
	fallback_value := contextual_value if contextual else check_eval(state, fallback, scratch)
	if state.error != .None {
		return {ok = false}
	}
	if !fallback_value.ok {
		return {ok = false}
	}
	if fallback_value.deferred {
		return Check_Value{spelling = spelling, deferred = true, ok = true}
	}
	if fallback_value.poisoned || fallback_value.gated {
		return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}
	}
	if fallback_value.is_type {
		message, message_ok := check_pool_compose(state, "'", fallback_value.spelling, "' is not an expression but a type")
		if !message_ok || !check_report(state, fallback_node.span, "SEM010", message) {return {ok = false}}
		return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}
	}
	void_fallback := false
	if fallback_value.call_proc != 0 {
		count, count_ok := check_call_result_count(state, fallback_value.call_proc)
		if !count_ok {
			return {ok = false}
		}
		if count == 0 {
			if !fallback_value.diverging {
				if !check_gate_call_value(state, &fallback_value, fallback_node.span) {return {ok = false}}
				return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}
			}
			void_fallback = true
		} else if count > 1 {
			if !check_gate_call_value(state, &fallback_value, fallback_node.span) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}
		}
	}
	// A diverging void-call fallback never yields: the answer
	// still carries the first result type for value positions.
	// Anything else converts toward it with declaration
	// rendering; assertion builtins check through their own
	// checker, so erroneous calls poison like any other
	// fallback instead of misreporting.
	if !void_fallback {
		goal_spelling, goal_ok := semantic.render_member_type(state.artifact, first, state.description, scratch)
		if !goal_ok {
			return {ok = false}
		}
		value := semantic.Declare_Value{span = fallback_node.span, value = fallback_value.operand, spelling = fallback_value.spelling, folded = fallback_value.folded, name = fallback_value.name, is_nil = fallback_value.is_nil, addressable = check_declare_addressable(state, state.active, fallback, fallback_value)}
		// Equality results are checked as untyped constants when a union
		// supplies the context, including through enclosing parentheses.
		if fallback_value.operand.boolean_result && fallback_value.operand.constant != 0 && check_union_operand_type(state, first) && selector_node.kind == .Binary_Expression {
			operator, operator_ok := check_operator_child(state, selector_id)
			if operator_ok {
				operator_text, text_ok := check_node_text(state, operator)
				op, op_ok := check_binary_op(operator_text)
				if text_ok && op_ok && (op == .Eq || op == .Ne) {
					inner_text, inner_ok := check_node_text(state, selector_node)
					if !inner_ok {return {ok = false}}
					value.span, value.spelling = selector_node.span, inner_text
					value.value.type, value.value.boolean_result = 0, false
				}
			}
		}
		found, declare_error := semantic.check_or_else_value(state.artifact, first, goal_spelling, value, state.description, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if declare_error == .Exhausted {
			state.error = .Capacity
			return {ok = false}
		}
		if declare_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		failed := check_error_reported(state, found)
		if !check_drain(state, found) {
			return {ok = false}
		}
		if failed {
			return Check_Value{spelling = spelling, poisoned = true, or_statement_failed = statement, ok = true}
		}
	}
	return Check_Value{operand = semantic.Operand{type = first}, spelling = spelling, ok = true}
}

// Answers one iteration membership-test operand type: map keys
// and bit-set elements (integer `int` for range sets) behind
// aliases, distinct bindings, and one pointer hop. Anything else
// answers unhappy, so arrays, slices, strings, pointers, and
// ranges keep silent shadowing.
@(private="package")
check_shadow_member :: proc(state: ^Check_State, type: semantic.Type_ID) -> (member: semantic.Type_ID, ok: bool) {
	current := type
	for _ in 0..=64 {
		canonical, canonical_error := semantic.type_identity(state.artifact, current)
		if canonical_error != .None || canonical == 0 {
			return 0, false
		}
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None {
			return 0, false
		}
		#partial switch info.kind {
		case .Map:
			if info.elem_a == 0 {
				return 0, false
			}
			return info.elem_a, true
		case .Bit_Set:
			if info.elem_a != 0 {
				return info.elem_a, true
			}
			integer, integer_error := semantic.artifact_integer(state.artifact, true, 0)
			if integer_error != .None || integer == 0 {
				return 0, false
			}
			return integer, true
		case .Pointer:
			if info.elem_a == 0 {
				return 0, false
			}
			current = info.elem_a
		case .Distinct:
			if info.elem_a == 0 {
				return 0, false
			}
			current = info.elem_a
		case:
			return 0, false
		}
	}
	return 0, false
}

// Reports one range-loop binding that shadows a visible variable
// when the binding type matches the membership-test operand: only
// then does `name in iter` read as both. Constants, procedures,
// blanks, same-scope names, and mismatched types never report;
// finding or tool failures answer false so the caller stops.
@(private="package")
body_check_shadow_binding :: proc(walker: ^Body_Walker, name: string, span: source.Span, iterable: Check_Value) -> bool {
	state := walker.state
	if iterable.operand.type == 0 {
		return true
	}
	member, member_ok := check_shadow_member(state, iterable.operand.type)
	if !member_ok {
		return true
	}
	found, lookup_error := semantic.lookup_name(state.artifact, walker.scope, name)
	if lookup_error != .None || found == 0 {
		return true
	}
	own, scope_error := semantic.symbol_scope(state.artifact, found)
	if scope_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if own == walker.scope {
		return true
	}
	kind, kind_error := semantic.symbol_kind(state.artifact, found)
	if kind_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if kind != .Variable {
		return true
	}
	bound, type_error := semantic.symbol_type(state.artifact, found)
	if type_error != .None || bound == 0 {
		if type_error != .None {
			state.error = .Artifact_Failure
			return false
		}
		return true
	}
	equal, equal_error := semantic.types_equal(state.artifact, bound, member)
	if equal_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if !equal {
		return true
	}
	shadow_found, shadow_error := semantic.check_loop_shadow(name, span, iterable.spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], walker.scratch)
	if !body_fold_report(walker, shadow_found, shadow_error) {
		return false
	}
	if !check_drain(state, shadow_found) {
		return false
	}
	return true
}

// Checks an `or_else` statement with explicit statement context. Other
// expressions take the normal evaluator path.
@(private="package")
body_eval_statement_value :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID) -> Check_Value {
	state := walker.state
	root := body_unwrap_value(active, id)
	node, node_ok := check_at(active, root)
	if !node_ok || node.kind != .Or_Else_Expression {return check_eval(state, id, walker.scratch)}
	spelling, spelling_ok := check_node_text(state, node)
	if !spelling_ok {return {ok = false}}
	return check_or_else(state, node, root, spelling, walker.scratch, true)
}

// Reports an unused single-value `or_else` whose fallback failed.
@(private="package", require_results)
body_report_or_else_unused :: proc(walker: ^Body_Walker, active: []syntax.Node, id: syntax.Node_ID, invalid: bool) -> bool {
	state := walker.state
	node, node_ok := check_at(active, id)
	if !node_ok {return false}
	spelling, spelling_ok := check_node_text(state, node)
	if !spelling_ok {return false}
	span := node.span
	if invalid {span = check_invalid_value_span(state, id)}
	found, unused_error := semantic.check_or_else_unused(span, spelling, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !body_fold_report(walker, found, unused_error) {return false}
	return check_drain(state, found)
}

// Answers whether one statement value is an `or_else` root,
// unwrapped through parentheses.
@(private="package", require_results)
body_is_or_else :: proc(active: []syntax.Node, id: syntax.Node_ID) -> bool {
	root := body_unwrap_value(active, id)
	node, node_ok := check_at(active, root)
	return node_ok && node.kind == .Or_Else_Expression
}

// Answers whether one type iterates its values when named
// directly: only enums do, behind aliases and distinct bindings.
// Anything else answers false so types report the type-shape.
@(private="package", require_results)
body_type_iterates :: proc(state: ^Check_State, type: semantic.Type_ID) -> bool {
	current := type
	for _ in 0..=64 {
		canonical, canonical_error := semantic.type_identity(state.artifact, current)
		if canonical_error != .None || canonical == 0 {
			return false
		}
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None {
			return false
		}
		#partial switch info.kind {
		case .Enum:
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

// Answers whether one iteration type takes at most one binding:
// bit sets behind aliases and distinct bindings. Anything else
// answers false.
@(private="package", require_results)
check_bit_set_iter :: proc(state: ^Check_State, type: semantic.Type_ID) -> bool {
	current := type
	for _ in 0..=64 {
		canonical, canonical_error := semantic.type_identity(state.artifact, current)
		if canonical_error != .None || canonical == 0 {
			return false
		}
		info, info_error := semantic.type_info(state.artifact, canonical)
		if info_error != .None {
			return false
		}
		#partial switch info.kind {
		case .Bit_Set:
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

// Resolves one `or_branch` label against enclosing labels then
// scope names. Undeclared names report through the ordinary use
// entry and defer for selection; scope names report the shared
// not-a-label shape. Answers the target for containment.
@(private="package")
check_or_label :: proc(state: ^Check_State, label: syntax.Node_ID, scratch: mem.Allocator) -> (target: semantic.Label_Target, status: Or_Operand_Status) {
	_ = scratch
	label_node, label_ok := check_at(state.active, label)
	if !label_ok || label_node.kind != .Name {
		return .None, .Failed
	}
	name, text_ok := check_node_text(state, label_node)
	if !text_ok || len(name) == 0 {
		return .None, .Failed
	}
	if name == "_" {
		found, blank_error := semantic.check_blank_branch(label_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, blank_error) {
			return .None, .Failed
		}
		return .None, .Reported
	}
	if state.or_walker != nil {
		for i := len(state.or_walker.labels) - 1; i >= 0; i -= 1 {
			if state.or_walker.labels[i].name == name {
				return state.or_walker.labels[i].target, .Ok
			}
		}
	}
	scope := state.scope
	if state.or_walker != nil {
		scope = state.or_walker.scope
	}
	symbol, lookup_error := semantic.lookup_name(state.artifact, scope, name)
	if lookup_error == .Unresolved || (lookup_error == .None && symbol == 0) {
		if check_select_pending(state, name) {
			return .None, .Deferred
		}
		used, use_diagnostics, use_error := semantic.check_use(state.artifact, scope, name, label_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		_ = used
		if use_error == .Exhausted {
			state.error = .Capacity
			return .None, .Failed
		}
		if use_error != .None {
			state.error = .Artifact_Failure
			return .None, .Failed
		}
		if !check_drain(state, use_diagnostics) {
			return .None, .Failed
		}
		return .None, .Reported
	}
	if lookup_error != .None {
		state.error = .Artifact_Failure
		return .None, .Failed
	}
	found, label_error := semantic.check_or_label_mismatch(name, label_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if !check_reported(state, found, label_error) {
		return .None, .Failed
	}
	return .None, .Reported
}

// Evaluates one `or_return` expression: the operand must qualify
// and the enclosing procedure must supply matching results. The
// answer carries the first result type; the statement itself
// stays plain.
@(private="package")
check_or_return :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	operand, _, extra, op, parts_ok := check_or_parts(state, id)
	if !parts_ok || op != "or_return" || extra != 0 {
		return {ok = false}
	}
	first, last, status := check_or_operand(state, operand, op, true, scratch)
	if state.error != .None {
		return {ok = false}
	}
	if status != .Ok {
		value, value_ok := check_or_status_value(state, status, spelling)
		if !value_ok {
			return {ok = false}
		}
		if status == .Invalid_Optional {
			value.leading_value_failure, value.leading_value_start = true, node.span.start
		}
		return value
	}
	results := state.or_results
	if results.count == 0 {
		found, void_error := semantic.check_or_return_void(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, void_error) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if results.count > 1 && !results.all_named {
		found, named_error := semantic.check_or_return_named(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, named_error) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	if results.count == 1 && results.result_type != 0 {
		equal, equal_error := semantic.types_equal(state.artifact, last, results.result_type)
		if equal_error != .None {
			state.error = .Artifact_Failure
			return {ok = false}
		}
		accept := equal
		if !accept {
			canonical, canonical_error := semantic.type_identity(state.artifact, results.result_type)
			if canonical_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
			if info, info_error := semantic.type_info(state.artifact, canonical); info_error == .None && info.kind == .Any {
				accept = true
			} else if info_error != .None {
				state.error = .Artifact_Failure
				return {ok = false}
			}
		}
		if !accept {
			end_spelling, end_ok := semantic.render_member_type(state.artifact, last, state.description, scratch)
			if !end_ok || len(end_spelling) == 0 {
				return {ok = false}
			}
			goal := results.result_spelling
			if len(goal) == 0 {
				if rendered, rendered_ok := semantic.render_member_type(state.artifact, results.result_type, state.description, scratch); rendered_ok {
					goal = rendered
				}
			}
			found, end_error := semantic.check_or_return_end(node.span, end_spelling, goal, state.wire_messages[:], state.wire_labels[:], state.wire_text[:], scratch)
			if !check_reported(state, found, end_error) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, ok = true}
		}
	}
	if state.or_defers > 0 {
		found, defer_error := semantic.check_or_return_defer(node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, defer_error) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, ok = true}
	}
	return Check_Value{operand = semantic.Operand{type = first}, spelling = spelling, ok = true}
}

// Evaluates one `or_break` or `or_continue` expression: the
// operand must qualify and a matching construct must enclose the
// site. Labels resolve against enclosing labels then scope names;
// `or_continue` rejects switch targets. The answer carries the
// first result type; the statement itself stays plain.
@(private="package")
check_or_branch :: proc(state: ^Check_State, node: syntax.Node, id: syntax.Node_ID, spelling: string, scratch: mem.Allocator) -> Check_Value {
	operand, operator, label, op, parts_ok := check_or_parts(state, id)
	if !parts_ok {
		return {ok = false}
	}
	is_continue := op == "or_continue"
	if op != "or_break" && !is_continue {
		return {ok = false}
	}
	first, _, status := check_or_operand(state, operand, op, true, scratch)
	if state.error != .None {
		return {ok = false}
	}
	if status != .Ok && status != .Invalid_Optional {
		value, value_ok := check_or_status_value(state, status, spelling)
		if !value_ok {
			return {ok = false}
		}
		return value
	}
	if state.or_defers > 0 && label != 0 {
		label_node, label_ok := check_at(state.active, label)
		if !label_ok {return {ok = false}}
		found, defer_error := semantic.check_or_branch_defer(op, true, label_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, defer_error) {return {ok = false}}
		return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = status == .Invalid_Optional, leading_value_start = node.span.start, ok = true}
	}
	if state.or_defers > 0 && status == .Ok {
		found, defer_error := semantic.check_or_branch_defer(op, false, node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, defer_error) {return {ok = false}}
	}
	if label != 0 {
		target, label_status := check_or_label(state, label, scratch)
		if state.error != .None {
			return {ok = false}
		}
		if label_status != .Ok {
			value, value_ok := check_or_status_value(state, label_status, spelling)
			if !value_ok {
				return {ok = false}
			}
			if status == .Invalid_Optional {
				value.leading_value_failure, value.leading_value_start = true, node.span.start
			}
			return value
		}
		if is_continue && target != .Loop {
			label_node, label_ok := check_at(state.active, label)
			if !label_ok {
				return {ok = false}
			}
			name, text_ok := check_node_text(state, label_node)
			if !text_ok {
				return {ok = false}
			}
			found, switch_error := semantic.check_or_continue_switch(name, label_node.span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
			if !check_reported(state, found, switch_error) {
				return {ok = false}
			}
			return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = status == .Invalid_Optional, leading_value_start = node.span.start, ok = true}
		}
		if status == .Invalid_Optional {return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = true, leading_value_start = node.span.start, ok = true}}
		return Check_Value{operand = semantic.Operand{type = first}, spelling = spelling, ok = true}
	}
	operator_node, operator_ok := check_at(state.active, operator)
	if !operator_ok {
		return {ok = false}
	}
	point := source.Span{operator_node.span.file, operator_node.span.start, operator_node.span.start}
	contained := state.or_loops > 0 || (!is_continue && state.or_switches > 0)
	if state.or_inline > 0 || !contained {
		found, contain_error := semantic.check_or_branch_contain(is_continue, point, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if !check_reported(state, found, contain_error) {
			return {ok = false}
		}
		return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = status == .Invalid_Optional, leading_value_start = node.span.start, ok = true}
	}
	if state.or_defers > 0 || status == .Invalid_Optional {
		return Check_Value{spelling = spelling, poisoned = true, leading_value_failure = status == .Invalid_Optional, leading_value_start = node.span.start, ok = true}
	}
	return Check_Value{operand = semantic.Operand{type = first}, spelling = spelling, ok = true}
}
