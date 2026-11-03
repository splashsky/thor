package semantic

import "../diagnostic"
import "../source"
import "../target"
import "core:mem"

// Polymorphic procedure checking over driver-declared type variables
// (see polymorphism-checking.md). Type variables live in the type
// table as Poly kinds minted per declaration, so identity is the
// Type_ID and two identically named variables never compare equal.
// The driver owns `$` scopes and syntax: it declares variables,
// renders signatures and where-condition text, and evaluates where
// verdicts with semantic type queries. Semantic checking owns
// variable identity, declaration references, call-site inference,
// substitution, and the diagnostic shapes. Construction failures
// return Errors; language violations report SEM024 into caller
// buffers. Nil operands have no constant model yet, so nil inference
// stays deferred; rune literals arrive as integers and infer `int`.

// One polymorphic parameter: the declared pattern type holding Poly
// variables, an optional specialization pattern binding further
// variables, the driver type spelling, and an optional default.
// Value parameters such as `$N: int` are ordinary slots with concrete
// patterns; only bare variables infer. `length_bound` marks a
// call-time copy whose outermost array length the driver bound from
// a `$N` argument, with the composed `[V]element` spelling: when the
// element mentions no polymorphic variable, inference descends
// without count-matching so conversion reports the length failure,
// while variable elements keep the inference miss the reference
// reports. Recorded patterns never set it.
Poly_Param :: struct {
	name:             string,
	pattern:          Type_ID,
	spec:             Type_ID,
	spelling:         string,
	spec_spelling:    string,
	has_default:      bool,
	default:          Operand,
	default_span:     source.Span,
	default_spelling: string,
	length_bound:     bool,
	any_int:          bool,
}

// One driver-evaluated where condition in source order. The caller
// string renders the instantiation site as `path(line:col)`.
Poly_Where :: struct {
	spelling:    string,
	span:        source.Span,
	verdict:     Poly_Verdict,
	definitions: []string,
	caller:      string,
}

// Driver verdicts for one where condition: holding conditions stay
// silent, failing ones report definitions, and malformed ones
// report the constant-boolean requirement.
Poly_Verdict :: enum {
	Holds,
	Fails,
	Malformed,
}

// Checks result-type variable references against the declared
// variables collected from the parameter patterns. Every Poly
// variable in the result must be declared; anything else reports
// `Undeclared polymorphic parameter 'T' in return type` at the
// result span, with the previous declaration as a label when the
// driver knows one. Only first-order composites resolve here;
// nested procedures declare their own variables while struct,
// union, and length positions stay outside instantiation.
@(require_results)
check_poly_result :: proc(artifact: Artifact, declared: []Type_ID, result: Type_ID, result_span, prev_span: source.Span, has_prev: bool, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	if result == 0 {
		return drained(&state)
	}
	refs := make([dynamic]Type_ID, 0, 4, scratch)
	defer delete(refs)
	if collect_poly_refs(artifact, result, 0, &refs) != .None {
		return state.diagnostics, .Invalid_Type
	}
	for ref in refs {
		known := false
		for known_id in declared {
			if known_id == ref {
				known = true
				break
			}
		}
		if known {
			continue
		}
		name, name_error := poly_name(artifact, ref)
		if name_error != .None {
			return state.diagnostics, name_error
		}
		emit_poly_undeclared(&state, name, result_span, prev_span, has_prev)
	}
	return drained(&state)
}

// Reports a direct redeclaration using a caller-supplied primary span and
// previous declaration span. The caller owns the name and ordering policy.
@(require_results)
check_name_redeclaration :: proc(name: string, span, prev_span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	emit_redeclaration(&state, "SEM001", span, prev_span, "", name, "Give each declaration in a scope a distinct name.")
	return drained(&state)
}

// Collects Poly variable references under a type in first-order
// composites: aliases, distinct bindings, pointers, slices, arrays,
// and maps. Nested procedures, structs, and unions stay outside
// instantiation and are not descended.
@(private="package", require_results)
collect_poly_refs :: proc(artifact: Artifact, id: Type_ID, depth: int, refs: ^[dynamic]Type_ID) -> Error {
	if depth > 64 {
		return .Dangling_Reference
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return data_error
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return .Invalid_Type
	}
	info := data.types[int(id) - 1]
	switch info.kind {
	case .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return .Invalid_Kind
	case .Basic:
		return .None
	case .Poly:
		append(refs, id)
		return .None
	case .Alias, .Distinct, .Pointer, .Multi_Pointer, .Slice:
		return collect_poly_refs(artifact, info.elem_a, depth + 1, refs)
	case .Array:
		return collect_poly_refs(artifact, info.elem_a, depth + 1, refs)
	case .Matrix:
		return collect_poly_refs(artifact, info.elem_a, depth + 1, refs)
	case .Map:
		if collect_poly_refs(artifact, info.elem_a, depth + 1, refs) != .None {
			return .Dangling_Reference
		}
		return collect_poly_refs(artifact, info.elem_b, depth + 1, refs)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return .None
	}
	return .None
}

// Substitutes inferred types for variables, rebuilding first-order
// composites around substituted elements. Unlisted and uninferred
// variables keep their identity; structs, unions, procedures, and
// array lengths stay outside instantiation and pass through. The
// driver applies this per call slot to check generic bodies against
// each unique instantiation.
@(require_results)
substitute_poly :: proc(artifact: Artifact, id: Type_ID, vars, types: []Type_ID, depth: int) -> (Type_ID, Error) {
	if id == 0 {
		return 0, .None
	}
	if depth > 64 {
		return 0, .Dangling_Reference
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if u64(id) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	info := data.types[int(id) - 1]
	switch info.kind {
	case .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return 0, .Invalid_Kind
	case .Basic:
		return id, .None
	case .Poly:
		for variable, i in vars {
			if variable == id && i < len(types) && types[i] != 0 {
				return types[i], .None
			}
		}
		return id, .None
	case .Alias:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_alias(artifact, elem)
	case .Distinct:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_distinct(artifact, elem)
	case .Pointer:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_pointer(artifact, elem)
	case .Multi_Pointer:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_multi_pointer(artifact, elem)
	case .Slice:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_slice(artifact, elem)
	case .Array:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_array(artifact, elem, info.count)
	case .Map:
		key, key_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if key_error != .None {
			return 0, key_error
		}
		value, value_error := substitute_poly(artifact, info.elem_b, vars, types, depth + 1)
		if value_error != .None {
			return 0, value_error
		}
		return artifact_map(artifact, key, value)
	case .Matrix:
		elem, elem_error := substitute_poly(artifact, info.elem_a, vars, types, depth + 1)
		if elem_error != .None {
			return 0, elem_error
		}
		return artifact_matrix(artifact, elem, info.rows, info.cols)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return id, .None
	}
	return id, .None
}

// Infers variables from one bound argument: the specialization
// pattern matches first, then the parameter pattern descends.
// First binding wins per variable; later arguments convert toward
// inferred types instead of conflicting. A specialization mismatch
// reports `Argument's type ... does not satisfy the polymorphic
// constraint ...` and skips conversion for that argument. A
// concrete array-length conflict in the pattern reports mismatch
// for the caller to diagnose.
@(private="package", require_results)
infer_poly_arg :: proc(artifact: Artifact, param: Poly_Param, side: Side, vars: []Type_ID, types: []Type_ID, description: target.Description, span: source.Span, state: ^name_check_state) -> (skip: bool, mismatch: bool, error: Error) {
	if param.spec != 0 {
		matched, match_error := match_poly_spec(artifact, param.spec, param.spec_spelling, side, vars, types, description, span, state)
		if match_error != .None {
			return false, false, match_error
		}
		if !matched {
			return true, false, .None
		}
	}
	pattern_mismatch, pattern_error := infer_poly_pattern(artifact, param.pattern, side, vars, types, 0, param.length_bound)
	if pattern_error != .None {
		return false, false, pattern_error
	}
	return false, pattern_mismatch, .None
}

// Matches a specialization pattern against an argument type,
// binding nested variables. Untyped arguments never satisfy
// composite specializations; typed arguments must share the
// composite kind, descending through elements. Fixed array
// lengths must match exactly; a length conflict reports the
// constraint like any other kind conflict.
@(private="package", require_results)
match_poly_spec :: proc(artifact: Artifact, spec: Type_ID, spelling: string, side: Side, vars: []Type_ID, types: []Type_ID, description: target.Description, span: source.Span, state: ^name_check_state) -> (bool, Error) {
	if side.type == 0 {
		emit_poly_spec(state, span, domain_name(side), spelling)
		return false, .None
	}
	spec_info, spec_error := type_info(artifact, spec)
	if spec_error != .None {
		return false, spec_error
	}
	arg_info, arg_error := type_info(artifact, side.type)
	if arg_error != .None {
		return false, arg_error
	}
	switch spec_info.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return false, .Invalid_Kind
	case .Array:
		if arg_info.kind != .Array {
			argument, argument_ok := compose_poly_arg_text(state, artifact, side.type, description)
			if !argument_ok {
				state.exhausted = true
				return false, .None
			}
			emit_poly_spec(state, span, argument, spelling)
			return false, .None
		}
		if spec_info.count != arg_info.count {
			argument, argument_ok := compose_poly_arg_text(state, artifact, side.type, description)
			if !argument_ok {
				state.exhausted = true
				return false, .None
			}
			emit_poly_spec(state, span, argument, spelling)
			return false, .None
		}
		return match_poly_element(artifact, spec_info.elem_a, Side{type = arg_info.elem_a}, vars, types, spelling, span, description, state)
	case .Slice, .Pointer, .Multi_Pointer:
		if arg_info.kind != spec_info.kind {
			argument, argument_ok := compose_poly_arg_text(state, artifact, side.type, description)
			if !argument_ok {
				state.exhausted = true
				return false, .None
			}
			emit_poly_spec(state, span, argument, spelling)
			return false, .None
		}
		return match_poly_element(artifact, spec_info.elem_a, Side{type = arg_info.elem_a}, vars, types, spelling, span, description, state)
	case .Map:
		if arg_info.kind != .Map {
			argument, argument_ok := compose_poly_arg_text(state, artifact, side.type, description)
			if !argument_ok {
				state.exhausted = true
				return false, .None
			}
			emit_poly_spec(state, span, argument, spelling)
			return false, .None
		}
		key_ok, key_error := match_poly_element(artifact, spec_info.elem_a, Side{type = arg_info.elem_a}, vars, types, spelling, span, description, state)
		if key_error != .None {
			return false, .Dangling_Reference
		}
		if !key_ok {
			return false, .None
		}
		return match_poly_element(artifact, spec_info.elem_b, Side{type = arg_info.elem_b}, vars, types, spelling, span, description, state)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .Alias, .Distinct, .Poly, .String, .Struct, .Union, .Enum, .Bit_Set, .Matrix, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return true, .None
	}
	return true, .None
}

// Descends one specialization element. Inference errors fail the
// match; a concrete array-length conflict reports the constraint
// with the element spelling and fails the match.
@(private="package", require_results)
match_poly_element :: proc(artifact: Artifact, pattern: Type_ID, side: Side, vars: []Type_ID, types: []Type_ID, spelling: string, span: source.Span, description: target.Description, state: ^name_check_state) -> (bool, Error) {
	element_mismatch, element_error := infer_poly_pattern(artifact, pattern, side, vars, types, 0, false)
	if element_error != .None {
		return false, element_error
	}
	if element_mismatch {
		argument, argument_ok := compose_poly_arg_text(state, artifact, side.type, description)
		if !argument_ok {
			state.exhausted = true
			return false, .None
		}
		emit_poly_spec(state, span, argument, spelling)
		return false, .None
	}
	return true, .None
}

// Reports whether a pattern mentions a polymorphic variable at
// any depth: unreadable types answer true so callers keep the
// conservative inference miss. The driver uses this to leave
// polymorphic values untyped in generic body walks, so
// instantiation-dependent operations stay silent instead of
// misreporting against the unsubstituted variable.
@(require_results)
pattern_has_poly_var :: proc(artifact: Artifact, id: Type_ID, depth: int) -> bool {
	if depth > 64 {
		return true
	}
	info, info_error := type_info(artifact, id)
	if info_error != .None {
		return true
	}
	switch info.kind {
	case .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return true
	case .Basic:
		return false
	case .Poly:
		return true
	case .Alias, .Distinct, .Pointer, .Multi_Pointer, .Slice, .Array, .Matrix:
		return pattern_has_poly_var(artifact, info.elem_a, depth + 1)
	case .Map:
		return pattern_has_poly_var(artifact, info.elem_a, depth + 1) || pattern_has_poly_var(artifact, info.elem_b, depth + 1)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .String, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return false
	}
	return false
}
// Binds variables from a pattern against an argument side,
// descending through composite elements. Untyped sides bind their
// default type; typed sides bind exactly; composites without a
// matching typed shape bind nothing. Fixed array lengths must
// match exactly: a concrete length conflict reports mismatch for
// the caller to diagnose, since lengths carry no inference of
// their own yet. A length bound from a `$N` argument skips the
// outermost count check when the element mentions no polymorphic
// variable: the driver already fixed the goal, so only the element
// descends and conversion reports the failure.
@(private="package", require_results)
infer_poly_pattern :: proc(artifact: Artifact, pattern: Type_ID, side: Side, vars: []Type_ID, types: []Type_ID, depth: int, length_bound: bool) -> (mismatch: bool, error: Error) {
	if depth > 64 {
		return false, .Dangling_Reference
	}
	pattern_info, pattern_error := type_info(artifact, pattern)
	if pattern_error != .None {
		return false, pattern_error
	}
	if pattern_info.kind == .Poly {
		for variable, i in vars {
			if variable == pattern && i < len(types) && types[i] == 0 {
				bound, bound_error := infer_default_type(artifact, side)
				if bound_error != .None {
					return false, bound_error
				}
				types[i] = bound
				return false, .None
			}
		}
		return false, .None
	}
	if side.type == 0 {
		return false, .None
	}
	arg_info, arg_error := type_info(artifact, side.type)
	if arg_error != .None {
		return false, arg_error
	}
	switch pattern_info.kind {
	case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
		return false, .Invalid_Kind
	case .Array:
		if arg_info.kind != .Array {
			return false, .None
		}
		if pattern_info.count != arg_info.count {
			if !length_bound || pattern_has_poly_var(artifact, pattern_info.elem_a, 0) {
				return true, .None
			}
		}
		elem_side := Side{type = arg_info.elem_a}
		return infer_poly_pattern(artifact, pattern_info.elem_a, elem_side, vars, types, depth + 1, false)
	case .Pointer, .Multi_Pointer, .Slice:
		if arg_info.kind != pattern_info.kind {
			return false, .None
		}
		elem_side := Side{type = arg_info.elem_a}
		return infer_poly_pattern(artifact, pattern_info.elem_a, elem_side, vars, types, depth + 1, false)
	case .Map:
		if arg_info.kind != .Map {
			return false, .None
		}
		key_side := Side{type = arg_info.elem_a}
		key_mismatch, key_error := infer_poly_pattern(artifact, pattern_info.elem_a, key_side, vars, types, depth + 1, false)
		if key_error != .None {
			return false, .Dangling_Reference
		}
		if key_mismatch {
			return true, .None
		}
		value_side := Side{type = arg_info.elem_b}
		return infer_poly_pattern(artifact, pattern_info.elem_b, value_side, vars, types, depth + 1, false)
	case .Invalid, .Void, .Boolean, .Integer, .Float, .Alias, .Distinct, .Poly, .String, .Matrix, .Struct, .Union, .Enum, .Bit_Set, .Proc, .Any, .CString, .Typeid, .Raw_Pointer:
		return false, .None
	}
	return false, .None
}

// Outcome of reading one call argument as a `$N` array length in
// element counts: bound lengths carry the count; negative and
// overflowing integers name their own failures; non-constant
// integers need constness; anything else is not an integer at all.
Poly_Length_Status :: enum {
	Bound,
	Negative,
	Too_Large,
	Not_Constant,
	Not_Integer,
}

// Reads one call argument as a `$N` array length: integer constants
// bind, negative ones report Negative, integers past 64 bits report
// Too_Large, non-constant integers report Not_Constant, and every
// other shape reports Not_Integer, constant or not. Classification
// failures return an Error for the caller to treat as an unbound
// length without findings, matching the call loop's silent bailout.
@(require_results)
poly_length_value :: proc(artifact: Artifact, value: Operand, description: target.Description) -> (count: u64, status: Poly_Length_Status, error: Error) {
	side, side_error := classify(artifact, value, description)
	if side_error != .None {
		return 0, .Not_Constant, side_error
	}
	if side.class != .Integer && side.class != .Untyped_Int {
		return 0, .Not_Integer, .None
	}
	if side.constant == 0 || !side.has_text {
		return 0, .Not_Constant, .None
	}
	text := side.text
	if len(text) == 0 {
		return 0, .Not_Constant, .Invalid_Value
	}
	if text[0] == '-' {
		return 0, .Negative, .None
	}
	// Canonical integers are digits without leading zeros, so more
	// than 20 digits always overflow and exactly 20 compare against
	// the maximum; shorter runs cannot overflow.
	maximum := "18446744073709551615"
	if len(text) > len(maximum) {
		return 0, .Too_Large, .None
	}
	if len(text) == len(maximum) && text > maximum {
		return 0, .Too_Large, .None
	}
	bound := u64(0)
	for i := 0; i < len(text); i += 1 {
		if text[i] < '0' || text[i] > '9' {
			return 0, .Not_Constant, .Invalid_Value
		}
		bound = bound*10 + u64(text[i]-'0')
	}
	return bound, .Bound, .None
}

// Instantiates a polymorphic call: binds arguments positionally and
// by name with the call slice's binding diagnostics, infers variables
// from bound arguments in parameter order with first binding winning,
// reports uninferred variables at their first defaulted parameter,
// converts bound arguments toward substituted patterns, checks the
// first failing where condition, and answers the substituted result
// type. When inferred holds one slot per variable, it receives the
// inferred types (zero for uninferred) on every return, so the
// driver can check generic bodies per instantiation; anything else
// leaves inference unobserved. Fixed array lengths must match exactly; a length conflict
// reports `Cannot determine polymorphic type from parameter` and
// skips conversion for that argument. Defaults never infer; a lone
// survivor of binding elimination rechecks like procedure groups.
@(require_results)
check_poly_call :: proc(artifact: Artifact, name: string, params: []Poly_Param, vars: []Type_ID, result: Type_ID, wheres: []Poly_Where, args: []Call_Argument, span: source.Span, description: target.Description, scratch: mem.Allocator, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8, inferred: []Type_ID) -> (result_operand: Operand, diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, state.diagnostics, data_error
	}
	types: []Type_ID = nil
	if len(vars) > 0 {
		types = make([]Type_ID, len(vars), scratch)
		if types == nil {
			return {}, state.diagnostics, .Allocation_Failed
		}
	}
	defer if types != nil {
		delete(types, scratch)
	}
	defer if len(inferred) == len(types) {
		copy(inferred, types)
	}
	bound := make([]int, len(params), scratch)
	if bound == nil {
		return {}, state.diagnostics, .Allocation_Failed
	}
	defer delete(bound, scratch)
	for i in 0..<len(params) {
		bound[i] = -1
	}
	positionals := 0
	for arg in args {
		if arg.name == "" {
			positionals += 1
		}
	}
	overflowed := false
	position := 0
	for arg, index in args {
		if arg.name != "" {
			continue
		}
		if position >= len(params) {
			if !overflowed {
				emit_too_many(&state, span, name, len(params), positionals)
				overflowed = true
			}
			continue
		}
		bound[position] = index
		position += 1
	}
	for arg, index in args {
		if arg.name == "" {
			continue
		}
		target := -1
		for param, i in params {
			if param.name == arg.name {
				target = i
				break
			}
		}
		if target < 0 {
			emit_unknown_param(&state, arg.arg_span, arg.name)
			continue
		}
		if bound[target] >= 0 {
			emit_duplicate_param(&state, arg.arg_span, arg.name)
			continue
		}
		bound[target] = index
	}
	missing_reported := false
	for i in 0..<len(params) {
		if bound[i] >= 0 {
			continue
		}
		if params[i].has_default {
			continue
		}
		if !missing_reported {
			emit_missing_param(&state, span, params[i].name, type_spelling_or(params[i].spelling, artifact, params[i].pattern, description))
			missing_reported = true
		}
	}
	skipped := make([]bool, len(params), scratch)
	if skipped == nil {
		return {}, state.diagnostics, .Allocation_Failed
	}
	defer delete(skipped, scratch)
	for i in 0..<len(params) {
		if bound[i] < 0 {
			continue
		}
		argument, argument_error := classify(artifact, args[bound[i]].value, description)
		if argument_error != .None {
			return {}, state.diagnostics, .None
		}
		arg_skip, arg_mismatch, infer_error := infer_poly_arg(artifact, params[i], argument, vars, types, description, args[bound[i]].span, &state)
		if infer_error != .None {
			return {}, state.diagnostics, infer_error
		}
		if arg_mismatch {
			argument_text, argument_ok := compose_poly_arg_text(&state, artifact, argument.type, description)
			if !argument_ok {
				state.exhausted = true
				return {}, state.diagnostics, .None
			}
			emit_poly_determine(&state, args[bound[i]].span, argument_text, params[i].spelling)
			skipped[i] = true
		} else {
			skipped[i] = arg_skip
		}
	}
	for variable, i in vars {
		if i >= len(types) || types[i] != 0 {
			continue
		}
		for param in params {
			if !param.has_default {
				continue
			}
			refs := make([dynamic]Type_ID, 0, 4, scratch)
			defer delete(refs)
			if collect_poly_refs(artifact, param.pattern, 0, &refs) != .None {
				return {}, state.diagnostics, .Invalid_Type
			}
			if param.spec != 0 && collect_poly_refs(artifact, param.spec, 0, &refs) != .None {
				return {}, state.diagnostics, .Invalid_Type
			}
			found := false
			for ref in refs {
				if ref == variable {
					found = true
					break
				}
			}
			if found {
				emit_poly_infer(&state, artifact, variable, param.default_span, scratch)
				break
			}
		}
	}
	for i in 0..<len(params) {
		if bound[i] < 0 || skipped[i] {
			continue
		}
		argument, argument_error := classify(artifact, args[bound[i]].value, description)
		if argument_error != .None {
			return {}, state.diagnostics, .None
		}
		goal, goal_error := substitute_poly(artifact, params[i].pattern, vars, types, 0)
		if goal_error != .None {
			return {}, state.diagnostics, goal_error
		}
		goal_spelling := ""
		if params[i].length_bound {
			goal_spelling = params[i].spelling
		}
		_, _ = check_call_argument(artifact, data, goal, argument, args[bound[i]].span, args[bound[i]].spelling, args[bound[i]].folded, goal_spelling, args[bound[i]].addressable, params[i].any_int, description, scratch, &state)
	}
	for clause in wheres {
		switch clause.verdict {
		case .Holds:
			continue
		case .Fails:
			emit_poly_where(&state, clause, scratch)
		case .Malformed:
			emit_poly_malformed(&state, clause, scratch)
		}
		break
	}
	answered, answer_error := substitute_poly(artifact, result, vars, types, 0)
	if answer_error != .None {
		return {}, state.diagnostics, answer_error
	}
	return Operand{type = answered}, drained(&state)
}

// Reports a result type naming an undeclared variable, with the
// previous declaration as a label when the driver knows one.
@(private="package")
emit_poly_undeclared :: proc(state: ^name_check_state, name: string, result_span, prev_span: source.Span, has_prev: bool) {
	message, message_ok := compose_message(state, "Undeclared polymorphic parameter '", name, "' in return type")
	if !message_ok {
		state.exhausted = true
		return
	}
	labels: []diagnostic.Label = nil
	if has_prev {
		slot, slot_ok := reserve_label(state)
		if !slot_ok {
			state.exhausted = true
			return
		}
		state.labels[slot] = diagnostic.Label{span = prev_span, message = "Declared here."}
		labels = state.labels[slot:slot + 1]
	}
	append_message(state, diagnostic.Message{"SEM024", .Error, result_span, message, labels, nil, "Declare the variable as a parameter or remove it from the result."})
}

// Reports a variable no argument determines, at its first defaulted
// parameter, with the explicit-specialization guidance as a note.
@(private="package")
emit_poly_infer :: proc(state: ^name_check_state, artifact: Artifact, variable: Type_ID, span: source.Span, scratch: mem.Allocator) {
	name, name_error := poly_name(artifact, variable)
	if name_error != .None {
		state.exhausted = true
		return
	}
	message, message_ok := compose_message(state, "Cannot infer the polymorphic type '$", name, "' from this argument")
	if !message_ok {
		state.exhausted = true
		return
	}
	full, full_ok := compose_poly_note(state, name)
	if !full_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([]string, 1, scratch)
	notes[0] = full
	append_message(state, diagnostic.Message{"SEM024", .Error, span, message, nil, notes, "Name the type explicitly or determine it from another argument."})
}

// Renders the inference guidance note naming the variable twice:
// `\tname the type explicitly (e.g. 'T{...}'), or determine '$T'
// from another argument`.
@(private="package", require_results)
compose_poly_note :: proc(state: ^name_check_state, name: string) -> (string, bool) {
	head := "\tname the type explicitly (e.g. '"
	middle := "{...}'), or determine '$"
	tail := "' from another argument"
	need := len(head) + len(name) + len(middle) + len(name) + len(tail)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], name)
	at += len(name)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports an argument whose type misses a specialization pattern.
@(private="package")
emit_poly_spec :: proc(state: ^name_check_state, span: source.Span, argument, spec: string) {
	full, full_ok := compose_poly_spec_message(state, argument, spec)
	if !full_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM024", .Error, span, full, nil, nil, "Pass an argument matching the polymorphic constraint."})
}

// Renders `Argument's type '<arg>' does not satisfy the polymorphic
// constraint '<spec>'`.
@(private="package", require_results)
compose_poly_spec_message :: proc(state: ^name_check_state, argument, spec: string) -> (string, bool) {
	head := "Argument's type '"
	middle := "' does not satisfy the polymorphic constraint '"
	tail := "'"
	need := len(head) + len(argument) + len(middle) + len(spec) + len(tail)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], argument)
	at += len(argument)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], spec)
	at += len(spec)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Renders one argument type for polymorphic mismatch messages:
// fixed arrays spell `[<count>]<element>` with the shared goal
// spelling for the element; every other kind falls back to the
// shared spelling unchanged.
@(private="package", require_results)
compose_poly_arg_text :: proc(state: ^name_check_state, artifact: Artifact, id: Type_ID, description: target.Description) -> (string, bool) {
	info, info_error := type_info(artifact, id)
	if info_error != .None || info.kind != .Array {
		return target_spelling(artifact, id, description), true
	}
	digits: [32]u8
	count_text := render_u64(info.count, digits[:])
	element, element_ok := compose_poly_arg_text(state, artifact, info.elem_a, description)
	if !element_ok {
		return "", false
	}
	open := "["
	close := "]"
	need := len(open) + len(count_text) + len(close) + len(element)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], open)
	at += len(open)
	copy(state.text[at:], count_text)
	at += len(count_text)
	copy(state.text[at:], close)
	at += len(close)
	copy(state.text[at:], element)
	at += len(element)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports a bound argument whose concrete composite shape misses
// the parameter pattern: fixed array lengths must match exactly.
@(private="package")
emit_poly_determine :: proc(state: ^name_check_state, span: source.Span, argument, pattern: string) {
	full, full_ok := compose_poly_determine_message(state, argument, pattern)
	if !full_ok {
		state.exhausted = true
		return
	}
	append_message(state, diagnostic.Message{"SEM024", .Error, span, full, nil, nil, "Use an argument with a matching array length."})
}

// Renders `Cannot determine polymorphic type from parameter:
// '<arg>' to '<pattern>'`.
@(private="package", require_results)
compose_poly_determine_message :: proc(state: ^name_check_state, argument, pattern: string) -> (string, bool) {
	head := "Cannot determine polymorphic type from parameter: '"
	middle := "' to '"
	tail := "'"
	need := len(head) + len(argument) + len(middle) + len(pattern) + len(tail)
	if state.text_used + need > len(state.text) {
		return "", false
	}
	at := state.text_used
	copy(state.text[at:], head)
	at += len(head)
	copy(state.text[at:], argument)
	at += len(argument)
	copy(state.text[at:], middle)
	at += len(middle)
	copy(state.text[at:], pattern)
	at += len(pattern)
	copy(state.text[at:], tail)
	at += len(tail)
	state.text_used = at
	return string(state.text[at - need:at]), true
}

// Reports the first failing where condition with its definitions
// and the caller location. Empty reference padding lines cannot
// travel in notes, so they are skipped.
@(private="package")
emit_poly_where :: proc(state: ^name_check_state, clause: Poly_Where, scratch: mem.Allocator) {
	message, message_ok := compose_message(state, "'where' clause evaluated to false:", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([dynamic]string, 0, 3 + len(clause.definitions), scratch)
	condition, condition_ok := compose_message(state, "\t", clause.spelling, "")
	if !condition_ok {
		state.exhausted = true
		return
	}
	append(&notes, condition)
	header, header_ok := compose_message(state, "\tWith the following definitions:", "", "")
	if !header_ok {
		state.exhausted = true
		return
	}
	append(&notes, header)
	for definition in clause.definitions {
		line, line_ok := compose_message(state, "\t\t", definition, "")
		if !line_ok {
			state.exhausted = true
			return
		}
		append(&notes, line)
	}
	caller, caller_ok := compose_message(state, clause.caller, " at caller location", "")
	if !caller_ok {
		state.exhausted = true
		return
	}
	append(&notes, caller)
	append_message(state, diagnostic.Message{"SEM024", .Error, clause.span, message, nil, notes[:], "Satisfy the where clause for the inferred types."})
}

// Reports a where condition that never evaluates to a constant
// boolean, with the caller location as its only note.
@(private="package")
emit_poly_malformed :: proc(state: ^name_check_state, clause: Poly_Where, scratch: mem.Allocator) {
	message, message_ok := compose_message(state, "'where' clauses expect a constant boolean evaluation", "", "")
	if !message_ok {
		state.exhausted = true
		return
	}
	caller, caller_ok := compose_message(state, clause.caller, " at caller location", "")
	if !caller_ok {
		state.exhausted = true
		return
	}
	// Scratch-owned: the backing array escapes into the message and
	// lives as long as the caller's diagnostics, like composed text.
	notes := make([]string, 1, scratch)
	notes[0] = caller
	append_message(state, diagnostic.Message{"SEM024", .Error, clause.span, message, nil, notes, "Write a constant boolean condition over the polymorphic parameters."})
}

// Reports a default on a `$` parameter: type parameters span the
// declared type while constant parameters span the default value,
// and the caller chooses which span to pass.
@(require_results)
check_poly_param_default :: proc(is_type_param: bool, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message := "Constant parameters cannot have a default value"
	help := "Remove the default value from the constant parameter."
	if is_type_param {
		message = "A type parameter may not have a default value"
		help = "Remove the default value from the type parameter."
	}
	append_message(&state, diagnostic.Message{"SEM024", .Error, span, message, nil, nil, help})
	return drained(&state)
}

// Reports a non-constant argument for a `$N` value parameter,
// naming the argument spelling the reference names.
@(require_results)
check_poly_const_arg :: proc(spelling: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	message, message_ok := compose_message(&state, "Expected a constant value for this polymorphic name parameter, got ", spelling, "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM024", .Error, span, message, nil, nil, "Pass a compile-time constant value for the parameter."})
	return drained(&state)
}

// Reports an array length that is not a constant integer: a bare
// name blames the offending scope name while an empty one blames
// the instantiation value.
@(require_results)
check_poly_length_count :: proc(name: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	middle := ""
	if len(name) > 0 {
		middle = ", got "
	}
	message, message_ok := compose_message(&state, "Array count must be a constant integer", middle, name)
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM024", .Error, span, message, nil, nil, "Use a constant integer array length."})
	return drained(&state)
}

// Reports a bound `$N` value outside the array-length domain,
// rendering the folded value text the reference renders.
@(require_results)
check_poly_length_bound :: proc(negative: bool, value_text: string, span: source.Span, messages: []diagnostic.Message, labels: []diagnostic.Label, text: []u8) -> (diagnostics: int, error: Error) {
	state := name_check_state{messages = messages, labels = labels, text = text}
	head := "Array count too large, "
	if negative {
		head = "Invalid negative array count, "
	}
	message, message_ok := compose_message(&state, head, value_text, "")
	if !message_ok {
		state.exhausted = true
		return drained(&state)
	}
	append_message(&state, diagnostic.Message{"SEM024", .Error, span, message, nil, nil, "Use a constant integer array length."})
	return drained(&state)
}
