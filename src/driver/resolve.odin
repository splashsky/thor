package driver

import "core:mem"
import "../source"
import "../syntax"
import "../diagnostic"
import "../semantic"
import "../target"

// Resolution of type expressions to semantic types: builtins,
// composites, `$` variables, and `$` specializations. The driver
// owns the syntax side of this seam; semantic owns the types.
// Anything outside the supported shapes fails closed without a
// diagnostic so the driver can decide coverage per declaration.
// Bit-set construction measures widths against the caller's
// explicit target description with transient bigint temporaries
// on the caller's scratch, so both travel in the resolver state;
// the description is never inferred from the compiler host.
Resolve_Result :: struct {
	// Pattern to match or convert toward, and the specialization
	// constraint (0 when the pattern is plain).
	pattern, spec: semantic.Type_ID,
	// Source spelling of the whole expression.
	spelling: string,
	// Undeclared name and its span, valid only when the error is
	// .Undeclared_Name.
	missing_name: string,
	missing_span: source.Span,
}

// How resolution failed. Artifact failures cover every
// semantic construction error.
Resolve_Error :: enum {
	None,
	Undeclared_Name,
	Unsupported_Shape,
	Artifact_Failure,
}

// Resolves one type expression: `root` is the expression node
// (region roots descend automatically). `$T` mints a fresh
// `Poly` variable on first use and reuses it after, recorded
// as a `Type_Name` symbol spelled `$T` in `scope` so plain `T`
// never collides. The spelling borrows the snapshot text.
@(private="package", require_results)
resolve_type :: proc(artifact: semantic.Artifact, scope: semantic.Scope_ID, snapshot: source.Snapshot, nodes: []syntax.Node, root: syntax.Node_ID, description: target.Description, scratch: mem.Allocator, matrix_cache: ^Matrix_Dim_Cache) -> (result: Resolve_Result, error: Resolve_Error) {
	view, view_error := source.view(snapshot)
	if view_error != .None {
		return {}, .Artifact_Failure
	}
	resolver := Resolver{artifact = artifact, scope = scope, text = view.text, nodes = nodes, description = description, scratch = scratch, matrix_cache = matrix_cache}
	pattern, spec := resolve_node(&resolver, root, 0)
	if resolver.error != .None {
		result.missing_name = resolver.failure_name
		result.missing_span = resolver.failure_span
		return result, resolver.error
	}
	root_node, root_ok := resolve_at(nodes, root)
	if !root_ok || u64(root_node.span.end) > u64(len(view.text)) {
		return {}, .Unsupported_Shape
	}
	result.pattern = pattern
	result.spec = spec
	result.spelling = view.text[root_node.span.start:root_node.span.end]
	return result, .None
}

// Resolves one type expression like `resolve_type`, collecting
// freshly minted `$` variables into `minted` in first-appearance
// order. Callers sharing one scope across parts get reuse plus an
// ordered variable list for generic signatures.
@(private="package", require_results)
resolve_pattern :: proc(artifact: semantic.Artifact, scope: semantic.Scope_ID, snapshot: source.Snapshot, nodes: []syntax.Node, root: syntax.Node_ID, minted: ^[dynamic]semantic.Type_ID, description: target.Description, scratch: mem.Allocator, matrix_cache: ^Matrix_Dim_Cache) -> (result: Resolve_Result, error: Resolve_Error) {
	view, view_error := source.view(snapshot)
	if view_error != .None {
		return {}, .Artifact_Failure
	}
	resolver := Resolver{artifact = artifact, scope = scope, text = view.text, nodes = nodes, minted = minted, poly_fallback = true, description = description, scratch = scratch, matrix_cache = matrix_cache}
	pattern, spec := resolve_node(&resolver, root, 0)
	if resolver.error != .None {
		result.missing_name = resolver.failure_name
		result.missing_span = resolver.failure_span
		return result, resolver.error
	}
	root_node, root_ok := resolve_at(nodes, root)
	if !root_ok || u64(root_node.span.end) > u64(len(view.text)) {
		return {}, .Unsupported_Shape
	}
	result.pattern = pattern
	result.spec = spec
	result.spelling = view.text[root_node.span.start:root_node.span.end]
	return result, .None
}

// Threaded resolution state. Failures latch the first error;
// later work short-circuits on it. A non-nil minted list collects
// freshly minted `$` variables in first-appearance order; reuses
// never append. When poly fallback is set, a plain identifier
// also resolves through an in-scope `$` variable minted earlier,
// so result and later parameter positions can reference declared
// variables without the sigil. The explicit target description
// and the caller scratch serve bit-set width measurement; both
// stay borrowed for the call and never enter the artifact.
// Threaded resolution state. Failures latch the first error;
// later work short-circuits on it. A non-nil minted list collects
// freshly minted `$` variables in first-appearance order; reuses
// never append. When poly fallback is set, a plain identifier
// also resolves through an in-scope `$` variable minted earlier,
// so result and later parameter positions can reference declared
// variables without the sigil. The explicit target description
// and the caller scratch serve bit-set width measurement; both
// stay borrowed for the call and never enter the artifact.
// Entries are keyed by the complete matrix or array type span.
Matrix_Dim_Status :: enum {
	Valid,
	Pending,
	Array_Count,
}

// One walk-validated matrix shape or array count by source span. Matrix
// entries carry the minted type or pending name; array entries carry the
// validated count. Entries live for one check_unit run; retries overwrite them.
Matrix_Dim_Entry :: struct {
	status: Matrix_Dim_Status,
	type:   semantic.Type_ID,
	count:  u64,
	name:   string,
	span:   source.Span,
}

// Walk-validated matrix dimensions and pure array counts by type span.
// Nil disables the cache so pure-resolve tests keep decimal-only behavior.
Matrix_Dim_Cache :: map[source.Span]Matrix_Dim_Entry

@(private="package")
Resolver :: struct {
	artifact:      semantic.Artifact,
	scope:         semantic.Scope_ID,
	text:          string,
	nodes:         []syntax.Node,
	error:         Resolve_Error,
	failure_name:  string,
	failure_span:  source.Span,
	minted:        ^[dynamic]semantic.Type_ID,
	poly_fallback: bool,
	description:   target.Description,
	scratch:       mem.Allocator,
	matrix_cache:  ^Matrix_Dim_Cache,
}

// Maximum composite nesting. Deeper shapes fail closed.
RESOLVE_DEPTH :: 64

// Maximum children examined on one node. Lists (parameter,
// field, member, and name lists) legitimately run wide, so the
// cap sits far above realistic shapes; anything wider keeps the
// unchecked path. Fixed-arity shapes still reject on count, so a
// wider collection cap only admits shapes their own checks
// accept.
RESOLVE_CHILDREN :: 64

// Answers one node by id. Id 0 and out-of-range ids fail.
@(private="package", require_results)
resolve_at :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (syntax.Node, bool) {
	if id == 0 || u64(id) > u64(len(nodes)) {
		return {}, false
	}
	return nodes[int(id) - 1], true
}

// Collects child ids in document order. More children than fit
// fails the shape.
@(private="package", require_results)
resolve_children :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> ([RESOLVE_CHILDREN]syntax.Node_ID, int, bool) {
	children: [RESOLVE_CHILDREN]syntax.Node_ID
	count := 0
	for node, i in nodes {
		if node.parent != id {
			continue
		}
		if count >= len(children) {
			return children, count, false
		}
		children[count] = syntax.Node_ID(i + 1)
		count += 1
	}
	return children, count, true
}

// Answers the source text of one node. Out-of-range spans fail.
@(private="package", require_results)
resolve_text :: proc(resolver: ^Resolver, node: syntax.Node) -> (string, bool) {
	if u64(node.span.end) > u64(len(resolver.text)) || node.span.start > node.span.end {
		return "", false
	}
	return resolver.text[node.span.start:node.span.end], true
}

// Answers a `$` variable, minting and recording it on first
// use. The scope symbol is spelled `$T` so plain `T` lookups
// never collide with it.
@(private="package", require_results)
resolve_poly :: proc(resolver: ^Resolver, name: string, span: source.Span) -> (semantic.Type_ID, bool) {
	spelling := make([]u8, len(name)+1, context.allocator)
	defer delete(spelling, context.allocator)
	if spelling == nil {
		return 0, false
	}
	spelling[0] = '$'
	copy(spelling[1:], name)
	key := string(spelling)
	existing, lookup_error := semantic.lookup_name(resolver.artifact, resolver.scope, key)
	if lookup_error == .None && existing != 0 {
		kind, kind_error := semantic.symbol_kind(resolver.artifact, existing)
		if kind_error != .None || kind != .Type_Name {
			return 0, false
		}
		variable, type_error := semantic.symbol_type(resolver.artifact, existing)
		if type_error != .None {
			return 0, false
		}
		return variable, true
	}
	if lookup_error != .None && lookup_error != .Unresolved {
		return 0, false
	}
	variable, poly_error := semantic.artifact_poly(resolver.artifact, name)
	if poly_error != .None || variable == 0 {
		return 0, false
	}
	if resolver.minted != nil {
		// This toolchain's append answers an element count: one
		// appended element reports 1 and an allocation failure 0.
		if append(resolver.minted, variable) != 1 {
			return 0, false
		}
	}
	_, symbol_error := semantic.artifact_symbol(resolver.artifact, key, resolver.scope, .Type_Name, variable, false, span)
	if symbol_error != .None {
		return 0, false
	}
	return variable, true
}

// Answers an already-minted `$` variable for a plain name without
// minting: signature positions after the declaration reference
// variables without the sigil. Anything absent or not a variable
// fails so the caller reports the plain name as undeclared.
@(private="package", require_results)
resolve_poly_ref :: proc(resolver: ^Resolver, name: string) -> (semantic.Type_ID, bool) {
	spelling := make([]u8, len(name)+1, context.allocator)
	defer delete(spelling, context.allocator)
	if spelling == nil {
		return 0, false
	}
	spelling[0] = '$'
	copy(spelling[1:], name)
	key := string(spelling)
	existing, lookup_error := semantic.lookup_name(resolver.artifact, resolver.scope, key)
	if lookup_error != .None || existing == 0 {
		return 0, false
	}
	kind, kind_error := semantic.symbol_kind(resolver.artifact, existing)
	if kind_error != .None || kind != .Type_Name {
		return 0, false
	}
	variable, type_error := semantic.symbol_type(resolver.artifact, existing)
	if type_error != .None || variable == 0 {
		return 0, false
	}
	return variable, true
}

// Answers a builtin type name. Anything else is not a builtin;
// artifact failures answer false for the caller to escalate.
@(private="package", require_results)
resolve_builtin_integer :: proc(resolver: ^Resolver, signed: bool, bits: u16) -> (semantic.Type_ID, bool) {
	id, error := semantic.artifact_integer(resolver.artifact, signed, bits)
	return id, error == .None && id != 0
}

// Answers a builtin float type name.
@(private="package", require_results)
resolve_builtin_float :: proc(resolver: ^Resolver, bits: u16) -> (semantic.Type_ID, bool) {
	id, error := semantic.artifact_float(resolver.artifact, bits)
	return id, error == .None && id != 0
}

// Answers a builtin plain-kind type name.
@(private="package", require_results)
resolve_builtin_plain :: proc(resolver: ^Resolver, kind: semantic.Type_Kind) -> (semantic.Type_ID, bool) {
	id, error := semantic.artifact_type(resolver.artifact, kind)
	return id, error == .None && id != 0
}

// Answers a builtin type name. Anything else is not a builtin.
@(private="package", require_results)
resolve_builtin :: proc(resolver: ^Resolver, name: string) -> (semantic.Type_ID, bool) {
	switch name {
	case "int":
		return resolve_builtin_integer(resolver, true, 0)
	case "uint":
		return resolve_builtin_integer(resolver, false, 0)
	case "i8":
		return resolve_builtin_integer(resolver, true, 8)
	case "i16":
		return resolve_builtin_integer(resolver, true, 16)
	case "i32":
		return resolve_builtin_integer(resolver, true, 32)
	case "i64":
		return resolve_builtin_integer(resolver, true, 64)
	case "u8":
		return resolve_builtin_integer(resolver, false, 8)
	case "u16":
		return resolve_builtin_integer(resolver, false, 16)
	case "u32":
		return resolve_builtin_integer(resolver, false, 32)
	case "u64":
		return resolve_builtin_integer(resolver, false, 64)
	case "f16":
		return resolve_builtin_float(resolver, 16)
	case "f32":
		return resolve_builtin_float(resolver, 32)
	case "f64":
		return resolve_builtin_float(resolver, 64)
	case "bool":
		return resolve_builtin_plain(resolver, .Boolean)
	case "b8", "b16", "b32", "b64":
		bits: u16
		switch name {
		case "b8": bits = 8
		case "b16": bits = 16
		case "b32": bits = 32
		case "b64": bits = 64
		}
		id, error := semantic.artifact_boolean(resolver.artifact, bits)
		return id, error == .None && id != 0
	case "string":
		return resolve_builtin_plain(resolver, .String)
	case "any":
		return resolve_builtin_plain(resolver, .Any)
	case "cstring":
		return resolve_builtin_plain(resolver, .CString)
	case "rawptr":
		return resolve_builtin_plain(resolver, .Raw_Pointer)
	case "typeid":
		return resolve_builtin_plain(resolver, .Typeid)
	case "uintptr":
		id, uintptr_error := semantic.artifact_uintptr(resolver.artifact)
		return id, uintptr_error == .None && id != 0
	}
	return 0, false
}

// Answers a decimal array count. Anything else (including `$N`
// lengths, which have no artifact encoding yet) fails.
@(private="package", require_results)
resolve_count :: proc(text: string) -> (u64, bool) {
	if len(text) == 0 {
		return 0, false
	}
	count: u64 = 0
	for i := 0; i < len(text); i += 1 {
		if text[i] < '0' || text[i] > '9' {
			return 0, false
		}
		digit := u64(text[i] - '0')
		if count > (max(u64)-digit)/10 {
			return 0, false
		}
		count = count*10 + digit
	}
	return count, true
}

// Latches an unsupported shape and answers zeros.
@(private="package")
resolve_fail :: proc(resolver: ^Resolver) -> (semantic.Type_ID, semantic.Type_ID) {
	if resolver.error == .None {
		resolver.error = .Unsupported_Shape
	}
	return 0, 0
}

// Resolves one node to a (pattern, spec) pair. Plain shapes
// answer a zero spec; `$T/S` answers the variable with the
// resolved constraint. Any failure latches the resolver error
// and answers zeros.
@(private="package")
resolve_node :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	if resolver.error != .None || depth > RESOLVE_DEPTH {
		if resolver.error == .None {
			resolver.error = .Unsupported_Shape
		}
		return 0, 0
	}
	node, node_ok := resolve_at(resolver.nodes, id)
	if !node_ok {
		return resolve_fail(resolver)
	}
	#partial switch node.kind {
	case .File, .Type_Region, .Parenthesized_Expression:
		children, count, children_ok := resolve_children(resolver.nodes, id)
		if !children_ok || count != 1 {
			return resolve_fail(resolver)
		}
		return resolve_node(resolver, children[0], depth + 1)
	case .Identifier_Expression:
		text, text_ok := resolve_text(resolver, node)
		if !text_ok {
			return resolve_fail(resolver)
		}
		found, lookup_error := semantic.lookup_name(resolver.artifact, resolver.scope, text)
		if lookup_error != .None || found == 0 {
			if lookup_error != .None && lookup_error != .Unresolved {
				resolver.error = .Artifact_Failure
				return 0, 0
			}
			if builtin, builtin_ok := resolve_builtin(resolver, text); builtin_ok {
				return builtin, 0
			}
			if resolver.poly_fallback {
				if variable, variable_ok := resolve_poly_ref(resolver, text); variable_ok {
					return variable, 0
				}
			}
			resolver.error = .Undeclared_Name
			resolver.failure_name = text
			resolver.failure_span = node.span
			return 0, 0
		}
		kind, kind_error := semantic.symbol_kind(resolver.artifact, found)
		if kind_error != .None || kind != .Type_Name {
			resolver.error = .Undeclared_Name
			resolver.failure_name = text
			resolver.failure_span = node.span
			return 0, 0
		}
		named, type_error := semantic.symbol_type(resolver.artifact, found)
		if type_error != .None || named == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return named, 0
	case .Polymorphic_Type:
		children, count, children_ok := resolve_children(resolver.nodes, id)
		if !children_ok || (count != 2 && count != 4) {
			return resolve_fail(resolver)
		}
		name_node, name_ok := resolve_at(resolver.nodes, children[1])
		if !name_ok || name_node.kind != .Name {
			return resolve_fail(resolver)
		}
		name, text_ok := resolve_text(resolver, name_node)
		if !text_ok || len(name) == 0 {
			return resolve_fail(resolver)
		}
		variable, variable_ok := resolve_poly(resolver, name, name_node.span)
		if !variable_ok {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		if count == 2 {
			return variable, 0
		}
		constraint, constraint_spec := resolve_node(resolver, children[3], depth + 1)
		if resolver.error != .None {
			return 0, 0
		}
		if constraint_spec != 0 {
			return resolve_fail(resolver)
		}
		return variable, constraint
	case .Pointer_Type:
		element, element_spec := resolve_composite_element(resolver, id, depth, true)
		if resolver.error != .None || element_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		pointer, pointer_error := semantic.artifact_pointer(resolver.artifact, element)
		if pointer_error != .None || pointer == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return pointer, 0
	case .Distinct_Type:
		base, base_spec := resolve_composite_element(resolver, id, depth, true)
		if resolver.error != .None || base_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		made, made_error := semantic.artifact_distinct(resolver.artifact, base)
		if made_error != .None || made == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return made, 0
	case .Slice_Type:
		element, element_spec := resolve_composite_element(resolver, id, depth, false)
		if resolver.error != .None || element_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		slice, slice_error := semantic.artifact_slice(resolver.artifact, element)
		if slice_error != .None || slice == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return slice, 0
	case .Multi_Pointer_Type:
		element, element_spec := resolve_composite_element(resolver, id, depth, false)
		if resolver.error != .None || element_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		multi, multi_error := semantic.artifact_multi_pointer(resolver.artifact, element)
		if multi_error != .None || multi == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return multi, 0
	case .Array_Type:
		parameters, element, element_spec, shape_ok := resolve_headered_element(resolver, id, depth)
		if !shape_ok || resolver.error != .None || element_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		count_children, count_number, count_children_ok := resolve_children(resolver.nodes, parameters)
		if !count_children_ok || count_number != 1 {
			return resolve_fail(resolver)
		}
		count_node, count_ok := resolve_at(resolver.nodes, count_children[0])
		if !count_ok {
			return resolve_fail(resolver)
		}
		count: u64
		count_value_ok := false
		if resolver.matrix_cache != nil {
			if entry, cached := resolver.matrix_cache[node.span]; cached && entry.status == .Array_Count {
				count = entry.count
				count_value_ok = true
			}
		}
		if !count_value_ok {
			count_text, count_text_ok := resolve_text(resolver, count_node)
			if !count_text_ok {return resolve_fail(resolver)}
			count, count_value_ok = resolve_count(count_text)
		}
		if !count_value_ok {
			return resolve_fail(resolver)
		}
		array, array_error := semantic.artifact_array(resolver.artifact, element, count)
		if array_error != .None || array == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return array, 0
	case .Map_Type:
		parameters, element, element_spec, shape_ok := resolve_headered_element(resolver, id, depth)
		if !shape_ok || resolver.error != .None || element_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		key_children, key_count, key_children_ok := resolve_children(resolver.nodes, parameters)
		if !key_children_ok || key_count != 1 {
			return resolve_fail(resolver)
		}
		key, key_spec := resolve_node(resolver, key_children[0], depth + 1)
		if resolver.error != .None || key_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		mapping, map_error := semantic.artifact_map(resolver.artifact, key, element)
		if map_error != .None || mapping == 0 {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return mapping, 0
	case .Struct_Type:
		return resolve_struct_type(resolver, id, depth)
	case .Union_Type:
		return resolve_union_type(resolver, id, depth)
	case .Procedure_Type:
		return resolve_proc_type(resolver, id, depth)
	case .Matrix_Type:
		return resolve_matrix_type(resolver, id, node, depth)
	case .Bit_Set_Type:
		return resolve_bit_set_type(resolver, id, depth)
	case .Type_Directive:
		return resolve_type_directive(resolver, id, depth)
	case:
		return resolve_fail(resolver)
	}
}

// Unwraps one `#simd` directive to its array/slice operand type:
// the parser already enforces array/slice syntax after `#simd`,
// and vector elements check exactly like their array. Every other
// type directive keeps the unchecked path; simd-specific indexing
// rules stay with their owning box.
@(private="package", require_results)
resolve_type_directive :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	children, count, children_ok := resolve_children(resolver.nodes, id)
	if !children_ok || count != 3 {
		return resolve_fail(resolver)
	}
	operator, operator_ok := resolve_at(resolver.nodes, children[0])
	if !operator_ok || operator.kind != .Operator {
		return resolve_fail(resolver)
	}
	name, name_ok := resolve_at(resolver.nodes, children[1])
	if !name_ok || name.kind != .Name {
		return resolve_fail(resolver)
	}
	text, text_ok := resolve_text(resolver, name)
	if !text_ok || text != "simd" {
		return resolve_fail(resolver)
	}
	return resolve_node(resolver, children[2], depth + 1)
}

// Dissects one Matrix_Type node into its row, column, and element
// children: the keyword operator, the bracketed row/comma/column
// parameters, then the element type. Anything else fails so
// callers keep the unchecked path.
@(private="package", require_results)
matrix_type_parts :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (row, col, elem: syntax.Node_ID, ok: bool) {
	head, head_count, head_ok := resolve_children(nodes, id)
	if !head_ok || head_count != 3 {
		return 0, 0, 0, false
	}
	params_node, params_ok := resolve_at(nodes, head[1])
	if !params_ok || params_node.kind != .Type_Parameters {
		return 0, 0, 0, false
	}
	parts, part_count, parts_ok := resolve_children(nodes, head[1])
	if !parts_ok || part_count != 3 {
		return 0, 0, 0, false
	}
	comma, comma_ok := resolve_at(nodes, parts[1])
	if !comma_ok || comma.kind != .Operator {
		return 0, 0, 0, false
	}
	if parts[0] == 0 || parts[2] == 0 || head[2] == 0 {
		return 0, 0, 0, false
	}
	return parts[0], parts[2], head[2], true
}

// Whether one identifier names a declared-but-untyped symbol that a
// later fixpoint pass may resolve: the pending dependency for a
// deferred matrix dimension. Anything else answers unhappy without
// findings so callers keep their own path.
@(private="package", require_results)
matrix_pending_name :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> (name: string, span: source.Span, found: bool) {
	root, root_ok := check_at(nodes, id)
	if !root_ok {
		return "", {}, false
	}
	current := id
	current_node := root
	for _ in 0..=8 {
		if current_node.kind == .Parenthesized_Expression {
			inner, inner_count, inner_ok := resolve_children(nodes, current)
			if !inner_ok || inner_count != 1 {
				return "", {}, false
			}
			next, next_ok := resolve_at(nodes, inner[0])
			if !next_ok {
				return "", {}, false
			}
			current = inner[0]
			current_node = next
			continue
		}
		if current_node.kind != .Identifier_Expression {
			return "", {}, false
		}
		text, text_ok := check_node_text(state, current_node)
		if !text_ok || len(text) == 0 {
			return "", {}, false
		}
		resolved, lookup_error := semantic.lookup_name(state.artifact, state.scope, text)
		if lookup_error != .None || resolved == 0 {
			return "", {}, false
		}
		symbol_type, type_error := semantic.symbol_type(state.artifact, resolved)
		if type_error != .None {
			return "", {}, false
		}
		if symbol_type != 0 {
			return "", {}, false
		}
		return text, current_node.span, true
	}
	return "", {}, false
}

// One evaluated matrix dimension: the operand with its folded
// text, source spelling, span, and outcome class.
Matrix_Dim_Value :: struct {
	operand:  semantic.Operand,
	folded:   string,
	spelling: string,
	span:     source.Span,
	deferred: bool,
	poisoned: bool,
	erred:    bool,
	pending:  bool,
	name:     string,
}

// Accepts decimal literal arithmetic without names. Division and remainder
// require a divisor proven nonzero by the ordinary constant checker.
@(private="package")
array_count_pure_literal :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator, depth: int) -> bool {
	if depth >= 8 {return false}
	inner := offset_strip_parens(state, id)
	node, ok := check_at(nodes, inner)
	if !ok {return false}
	if node.kind == .Literal_Expression {
		text, text_ok := check_node_text(state, node)
		if !text_ok || len(text) == 0 || len(text) > 9 {return false}
		for i in 0..<len(text) {if text[i] < '0' || text[i] > '9' {return false}}
		return true
	}
	if node.kind == .Unary_Expression {
		op, op_ok := check_operator_child(state, inner)
		if !op_ok {return false}
		text, text_ok := check_node_text(state, op)
		if !text_ok || (text != "+" && text != "-") {return false}
		side: [1]syntax.Node_ID
		if check_operands(state, inner, side[:]) != 1 {return false}
		return array_count_pure_literal(state, nodes, side[0], scratch, depth + 1)
	}
	if node.kind != .Binary_Expression {return false}
	op, op_ok := check_operator_child(state, inner)
	if !op_ok {return false}
	text, text_ok := check_node_text(state, op)
	if !text_ok || (text != "+" && text != "-" && text != "*" && text != "/" && text != "%") {return false}
	sides: [2]syntax.Node_ID
	if check_operands(state, inner, sides[:]) != 2 {return false}
	if !array_count_pure_literal(state, nodes, sides[0], scratch, depth + 1) || !array_count_pure_literal(state, nodes, sides[1], scratch, depth + 1) {return false}
	if text == "/" || text == "%" {
		before := state.msg_used
		divisor := check_eval(state, sides[1], scratch)
		if state.error != .None || !divisor.ok || divisor.poisoned || divisor.deferred || divisor.operand.constant == 0 || state.msg_used != before {return false}
		folded := check_folded(state, divisor.operand.constant)
		order, err := semantic.const_cmp(folded, "0", scratch)
		if err == .Exhausted {state.error = .Capacity; return false}
		if err != .None || order == 0 {return false}
	}
	return true
}

// Evaluates a proven pure array count through the ordinary constant checker.
// Successful counts and diagnosed negative counts are cached; other rejected
// or deferred shapes retain their existing resolution path.
@(private="package")
check_array_pure_count :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) {
	node, ok := check_at(nodes, id)
	if !ok || node.kind != .Array_Type {return}
	kids: [8]syntax.Node_ID
	count := check_children(nodes, id, kids[:])
	if count < 0 {return}
	parameters, element: syntax.Node_ID
	for i in 0..<count {
		child, child_ok := check_at(nodes, kids[i])
		if !child_ok {return}
		if child.kind == .Type_Parameters {
			if parameters != 0 {return}
			parameters = kids[i]
		} else if child.kind != .Operator {
			if element != 0 {return}
			element = kids[i]
		}
	}
	bound: [1]syntax.Node_ID
	if parameters == 0 || check_children(nodes, parameters, bound[:]) != 1 {return}
	saved := state.active
	state.active = nodes
	defer state.active = saved
	bound_node, bound_ok := check_at(nodes, offset_strip_parens(state, bound[0]))
	written, written_ok := check_at(nodes, bound[0])
	if !bound_ok || !written_ok || (bound_node.kind != .Binary_Expression && bound_node.kind != .Unary_Expression) {return}
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, state.allocator, state.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	scratch := mem.dynamic_arena_allocator(&arena)
	if !array_count_pure_literal(state, nodes, bound[0], scratch, 0) {return}
	before := state.msg_used
	value := check_eval(state, bound[0], scratch)
	if state.error != .None || !value.ok || value.poisoned || value.deferred || value.operand.constant == 0 || state.msg_used != before {return}
	folded := check_folded(state, value.operand.constant)
	array_count, findings, err := semantic.check_recovery_array_count(folded, written.span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if err == .Exhausted {state.error = .Capacity; return}
	if err == .Negative_Count {
		if !array_negative_safe_element(state, nodes, node, element) {return}
		already_reported := false
		for i in 0..<state.msg_used {
			message := state.messages[i]
			if message.code == "SEM008" && message.primary == written.span && findings > 0 && message.message == state.wire_messages[0].message {already_reported = true; break}
		}
		if !already_reported && !check_drain(state, findings) {return}
		array_count = 0
	} else if err != .None || findings != 0 {return}
	if state.matrix_dims == nil {
		state.matrix_dims = make(Matrix_Dim_Cache, 8, state.allocator)
		if state.matrix_dims == nil {state.error = .Capacity; return}
	}
	state.matrix_dims[node.span] = Matrix_Dim_Entry{status = .Array_Count, count = array_count}
}

// Requires a direct, unshadowed builtin element and no enclosing composite.
@(private="package")
array_negative_safe_element :: proc(state: ^Check_State, nodes: []syntax.Node, array: syntax.Node, element: syntax.Node_ID) -> bool {
	elem, ok := check_at(nodes, element)
	if !ok || elem.kind != .Identifier_Expression {return false}
	name, name_ok := check_node_text(state, elem)
	if !name_ok || (name != "int" && name != "bool") || check_select_pending(state, name) {return false}
	symbol, err := semantic.lookup_name(state.artifact, state.scope, name)
	if err != .None && err != .Unresolved {state.error = .Artifact_Failure; return false}
	if symbol != 0 {return false}
	view, view_error := source.view(state.snapshot)
	if view_error != .None {return false}
	for token in state.tokens {
		if token.kind != .Identifier || token.span == elem.span {continue}
		if token.span.start > token.span.end || token.span.end > u64(len(view.text)) {return false}
		if view.text[token.span.start:token.span.end] == name {return false}
	}
	parent := array.parent
	for _ in 0..<64 {
		if parent == 0 {return true}
		ancestor, ancestor_ok := check_at(nodes, parent)
		if !ancestor_ok {return false}
		#partial switch ancestor.kind {
		case .Array_Type, .Pointer_Type, .Multi_Pointer_Type, .Slice_Type, .Map_Type, .Struct_Type, .Union_Type:
			return false
		}
		parent = ancestor.parent
	}
	return false
}

// Evaluates one matrix dimension expression, classifying the
// outcome for the caller: deferred dimensions with a pending
// name retry through the undeclared protocol, poisoned ones stay
// silent, and clean ones validate below. Warnings drain through
// without blocking validation.
@(private="package")
matrix_eval_dim :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID, scratch: mem.Allocator) -> Matrix_Dim_Value {
	value := Matrix_Dim_Value{}
	target, target_ok := check_at(nodes, id)
	if !target_ok {
		return value
	}
	value.span = target.span
	spelling, spelling_ok := check_node_text(state, target)
	if !spelling_ok || len(spelling) == 0 {
		return value
	}
	value.spelling = spelling
	before := state.msg_used
	evaluated := check_eval(state, id, scratch)
	if state.error != .None {
		return value
	}
	if !evaluated.ok {
		return value
	}
	if evaluated.deferred {
		value.deferred = true
		if name, span, found := matrix_pending_name(state, nodes, id); found {
			value.pending = true
			value.name = name
			value.span = span
		}
		return value
	}
	value.operand = evaluated.operand
	if evaluated.poisoned {
		value.poisoned = true
		return value
	}
	for i in before..<state.msg_used {
		if state.messages[i].severity == .Error {
			value.erred = true
		}
	}
	if evaluated.operand.constant != 0 {
		value.folded = check_folded(state, evaluated.operand.constant)
	}
	return value
}

// Validates one Matrix_Type node in a pure type position: both
// dimensions evaluate with diagnostics, the element resolves and
// checks its domain, and valid shapes cache their minted type by
// span for resolve_matrix_type. Reported dimensions keep the
// unchecked path; deferred ones with a pending name cache the
// dependency so resolution replays the undeclared protocol.
// Polymorphic shapes and tool failures stay silent. Answers false
// only when the state latched a tool failure.
@(private="package")
check_matrix_dims :: proc(state: ^Check_State, nodes: []syntax.Node, id: syntax.Node_ID) -> bool {
	node, node_ok := resolve_at(nodes, id)
	if !node_ok || node.kind != .Matrix_Type {
		return true
	}
	if resolve_has_poly(nodes, id, 0) {
		return true
	}
	row_id, col_id, elem_id, parts_ok := matrix_type_parts(nodes, id)
	if !parts_ok {
		return true
	}
	saved := state.active
	state.active = nodes
	defer state.active = saved
	arena_buf: [16384]u8
	arena: mem.Arena
	mem.arena_init(&arena, arena_buf[:])
	scratch := mem.arena_allocator(&arena)
	row := matrix_eval_dim(state, nodes, row_id, scratch)
	if state.error != .None {
		return false
	}
	row_folded, row_folded_ok := check_pool_copy(state, row.folded)
	if !row_folded_ok {
		state.error = .Capacity
		return false
	}
	row.folded = row_folded
	col := matrix_eval_dim(state, nodes, col_id, scratch)
	if state.error != .None {
		return false
	}
	col_folded, col_folded_ok := check_pool_copy(state, col.folded)
	if !col_folded_ok {
		state.error = .Capacity
		return false
	}
	col.folded = col_folded
	if row.erred || col.erred {
		return check_matrix_elem(state, nodes, elem_id, node.span, col.span, 0, 0, scratch, false)
	}
	if row.pending || col.pending {
		if state.matrix_dims == nil {
			state.matrix_dims = make(Matrix_Dim_Cache, 8, state.allocator)
			if state.matrix_dims == nil {
				state.error = .Capacity
				return false
			}
		}
		name, span := row.name, row.span
		if !row.pending {
			name, span = col.name, col.span
		}
		state.matrix_dims[node.span] = Matrix_Dim_Entry{status = .Pending, name = name, span = span}
		return true
	}
	if row.poisoned || col.poisoned || row.deferred || col.deferred {
		return true
	}
	rows_text, rows, rows_ok := check_matrix_validated(state, row, true, scratch)
	if state.error != .None {
		return false
	}
	cols_text, cols, cols_ok := check_matrix_validated(state, col, false, scratch)
	if state.error != .None {
		return false
	}
	if !rows_ok || !cols_ok {
		return check_matrix_elem(state, nodes, elem_id, node.span, col.span, 0, 0, scratch, false)
	}
	cacheable := true
	if rows * cols > semantic.MATRIX_CELL_LIMIT {
		cap_found, cap_error := semantic.check_matrix_cap(rows_text, cols_text, rows, cols, node.span, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if cap_error == .Exhausted {
			state.error = .Capacity
			return false
		}
		if !check_drain(state, cap_found) {
			return false
		}
		if cap_error != .None || cap_found > 0 {
			cacheable = false
		}
	}
	return check_matrix_elem(state, nodes, elem_id, node.span, col.span, rows, cols, scratch, cacheable)
}

// Validates one evaluated clean dimension through the semantic
// count checker, draining its findings. Answers the count with
// true, or zero with false when the dimension failed.
@(private="package")
check_matrix_validated :: proc(state: ^Check_State, value: Matrix_Dim_Value, is_row: bool, scratch: mem.Allocator) -> (text: string, count: u64, ok: bool) {
	text = ""
	if value.operand.constant != 0 {
		info, info_error := semantic.constant_info(state.artifact, value.operand.constant)
		if info_error != .None {
			state.error = .Artifact_Failure
			return "", 0, false
		}
		if info.kind == .Integer {
			text = value.folded
		} else if info.kind == .Rational {
			whole := len(value.folded) > 0
			for i in 0..<len(value.folded) {
				if value.folded[i] == '/' {
					whole = false
					break
				}
			}
			if whole {
				text = value.folded
			}
		}
	}
	got := ""
	if value.operand.constant == 0 {
		got = value.spelling
	}
	made, found, count_error := semantic.check_matrix_count(text, value.span, is_row, got, scratch, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
	if count_error == .Exhausted {
		state.error = .Capacity
		return "", 0, false
	}
	if !check_drain(state, found) {
		return "", 0, false
	}
	if count_error != .None {
		return "", 0, false
	}
	return text, made, true
}

// Resolves one matrix element type, checks its domain, and mints
// the validated shape into the dimension cache when the caller
// validated the dimensions. Undeclared elements replay through the
// ordinary protocol, caching the pending dependency only when the
// dimensions validated; anything else failing keeps the unchecked
// path. Answers false only on tool failure.
@(private="package")
check_matrix_elem :: proc(state: ^Check_State, nodes: []syntax.Node, elem_id: syntax.Node_ID, matrix_span, col_span: source.Span, rows, cols: u64, scratch: mem.Allocator, cache_valid: bool) -> bool {
	local := Resolver{artifact = state.artifact, scope = state.scope, text = state.text, nodes = nodes, description = state.description, scratch = scratch}
	made, spec := resolve_node(&local, elem_id, 0)
	if local.error == .Undeclared_Name {
		if cache_valid {
			if state.matrix_dims == nil {
				state.matrix_dims = make(Matrix_Dim_Cache, 8, state.allocator)
				if state.matrix_dims == nil {
					state.error = .Capacity
					return false
				}
			}
			state.matrix_dims[matrix_span] = Matrix_Dim_Entry{status = .Pending, name = local.failure_name, span = local.failure_span}
		}
		return true
	}
	if local.error == .Artifact_Failure {
		state.error = .Artifact_Failure
		return false
	}
	if local.error != .None || spec != 0 || made == 0 {
		return true
	}
	domain_ok, domain_poly, domain_error := matrix_element_ok(state.artifact, made)
	if domain_error != .None {
		state.error = .Artifact_Failure
		return false
	}
	if domain_poly {
		return true
	}
	if !domain_ok {
		canonical, canonical_error := semantic.type_identity(state.artifact, made)
		if canonical_error != .None || canonical == 0 {
			state.error = .Artifact_Failure
			return false
		}
		rendered, rendered_ok := semantic.render_member_type(state.artifact, canonical, state.description, scratch)
		if !rendered_ok {
			return true
		}
		found, elem_error := semantic.check_matrix_element(state.artifact, made, rendered, col_span, state.wire_messages[:], state.wire_labels[:], state.wire_text[:])
		if elem_error == .Exhausted {
			state.error = .Capacity
			return false
		}
		if !check_drain(state, found) {
			return false
		}
		return true
	}
	minted, mint_error := semantic.artifact_matrix(state.artifact, made, rows, cols)
	if mint_error != .None || minted == 0 {
		state.error = .Artifact_Failure
		return false
	}
	if !cache_valid {
		return true
	}
	if state.matrix_dims == nil {
		state.matrix_dims = make(Matrix_Dim_Cache, 8, state.allocator)
		if state.matrix_dims == nil {
			state.error = .Capacity
			return false
		}
	}
	state.matrix_dims[matrix_span] = Matrix_Dim_Entry{status = .Valid, type = minted}
	return true
}

// Whether one resolved element type may back a matrix: integers
// and floats pass through transparent aliases and distinct
// bindings. Polymorphic elements stay silent for the generic
// path; everything else fails so the walk reports the domain.
@(private="package", require_results)
matrix_element_ok :: proc(artifact: semantic.Artifact, elem: semantic.Type_ID) -> (ok: bool, poly: bool, error: semantic.Error) {
	current := elem
	for _ in 0..=8 {
		info, info_error := semantic.type_info(artifact, current)
		if info_error != .None {
			return false, false, info_error
		}
		if info.kind == .Poly {
			return false, true, .None
		}
		if info.kind != .Distinct && info.kind != .Alias {
			return info.kind == .Integer || info.kind == .Float, false, .None
		}
		if info.elem_a == 0 {
			return false, false, .Dangling_Reference
		}
		current = info.elem_a
	}
	return false, false, .Dangling_Reference
}

// Resolves one `matrix[R, C]T` type. Walk-validated shapes resolve
// through the dimension cache so non-decimal dimensions evaluate
// with diagnostics; pending entries replay the undeclared
// dependency through the ordinary protocol. Without the cache,
// decimal dimensions resolve with a validated element domain and
// anything else keeps the unchecked path.
@(private="package")
resolve_matrix_type :: proc(resolver: ^Resolver, id: syntax.Node_ID, node: syntax.Node, depth: int) -> (pattern, spec: semantic.Type_ID) {
	row, col, elem, parts_ok := matrix_type_parts(resolver.nodes, id)
	if !parts_ok {
		return resolve_fail(resolver)
	}
	if resolver.matrix_cache != nil {
		if entry, cached := resolver.matrix_cache[node.span]; cached {
			if entry.status == .Pending {
				resolver.error = .Undeclared_Name
				resolver.failure_name = entry.name
				resolver.failure_span = entry.span
				return 0, 0
			}
			if entry.status == .Valid {return entry.type, 0}
		}
	}
	row_node, row_ok := resolve_at(resolver.nodes, row)
	if !row_ok {
		return resolve_fail(resolver)
	}
	row_text, row_text_ok := resolve_text(resolver, row_node)
	if !row_text_ok {
		return resolve_fail(resolver)
	}
	col_node, col_ok := resolve_at(resolver.nodes, col)
	if !col_ok {
		return resolve_fail(resolver)
	}
	col_text, col_text_ok := resolve_text(resolver, col_node)
	if !col_text_ok {
		return resolve_fail(resolver)
	}
	rows, rows_ok := resolve_count(row_text)
	if !rows_ok || rows == 0 || rows > semantic.MATRIX_DIM_LIMIT {
		return resolve_fail(resolver)
	}
	cols, cols_ok := resolve_count(col_text)
	if !cols_ok || cols == 0 || cols > semantic.MATRIX_DIM_LIMIT {
		return resolve_fail(resolver)
	}
	if rows * cols > semantic.MATRIX_CELL_LIMIT {
		return resolve_fail(resolver)
	}
	made_elem, elem_spec := resolve_node(resolver, elem, depth + 1)
	if resolver.error != .None || elem_spec != 0 {
		if resolver.error == .None {
			resolver.error = .Unsupported_Shape
		}
		return 0, 0
	}
	domain_ok, domain_poly, domain_error := matrix_element_ok(resolver.artifact, made_elem)
	if domain_error != .None || !domain_ok || domain_poly {
		if domain_error != .None {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
		return resolve_fail(resolver)
	}
	made, made_error := semantic.artifact_matrix(resolver.artifact, made_elem, rows, cols)
	if made_error != .None || made == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	return made, 0
}

// Reads one signature parameter or result's names, type, and
// default nodes like the generic reader, but without
// diagnostics or defaults evaluation: operators must read `:`
// or `:=` in order, names must be plain identifiers, and
// anything else fails the shape. Polymorphic names stay
// outside; the poly gate above rejects them first.
@(private="package")
resolve_proc_param :: proc(resolver: ^Resolver, id: syntax.Node_ID, out_param: ^Sig_Param) -> bool {
	node, node_ok := resolve_at(resolver.nodes, id)
	if !node_ok || node.kind != .Parameter_Declaration {
		return false
	}
	kids: [16]syntax.Node_ID
	kid_count := 0
	for child_node, i in resolver.nodes {
		if child_node.parent != id {
			continue
		}
		if kid_count >= len(kids) {
			return false
		}
		kids[kid_count] = syntax.Node_ID(i + 1)
		kid_count += 1
	}
	out_param^ = Sig_Param{}
	others: [4]syntax.Node_ID
	other_count := 0
	operators: [4]string
	operator_count := 0
	for i in 0..<kid_count {
		child, child_ok := resolve_at(resolver.nodes, kids[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Parameter_Prefix_List:
			prefixes, prefix_ok := signature_parameter_prefixes(resolver.nodes, resolver.text, kids[i])
			if !prefix_ok { return false }
			out_param.no_alias = prefixes.no_alias
			out_param.by_ptr = prefixes.by_ptr
			out_param.no_capture = prefixes.no_capture
			out_param.any_int = prefixes.any_int
		case .Name_List:
			name_kids: [34]syntax.Node_ID
			name_count := 0
			for name_node, j in resolver.nodes {
				if name_node.parent != kids[i] {
					continue
				}
				if name_count >= len(name_kids) {
					return false
				}
				name_kids[name_count] = syntax.Node_ID(j + 1)
				name_count += 1
			}
			if name_count > GENERIC_PARAM_NAMES {
				return false
			}
			for j in 0..<name_count {
				name_node, name_ok := resolve_at(resolver.nodes, name_kids[j])
				if !name_ok { return false }
				if name_node.kind == .Prefixed_Name {
					parts: [4]syntax.Node_ID
					if check_children(resolver.nodes, name_kids[j], parts[:]) != 2 { return false }
					_, prefix_ok := signature_parameter_prefixes(resolver.nodes, resolver.text, parts[0])
					if !prefix_ok { return false }
					name_node, name_ok = resolve_at(resolver.nodes, parts[1])
				}
				if !name_ok || name_node.kind != .Name { return false }
				text, text_ok := resolve_text(resolver, name_node)
				if !text_ok {
					return false
				}
				if out_param.name_count >= len(out_param.names) {
					return false
				}
				out_param.names[out_param.name_count] = Sig_Name{text = text, span = name_node.span}
				out_param.name_count += 1
			}
		case .Operator:
			if operator_count >= len(operators) {
				return false
			}
			text, text_ok := resolve_text(resolver, child)
			if !text_ok || (text != ":" && text != "=") {
				return false
			}
			operators[operator_count] = text
			operator_count += 1
		case:
			if other_count >= len(others) {
				return false
			}
			others[other_count] = kids[i]
			other_count += 1
		}
	}
	if operator_count == 1 && operators[0] != ":" {
		return false
	}
	if operator_count == 2 && (operators[0] != ":" || operators[1] != "=") {
		return false
	}
	if operator_count > 2 {
		return false
	}
	if operator_count == 2 {
		if other_count > 2 || other_count == 0 {
			return false
		}
		if other_count == 2 {
			out_param.types = others[0]
		}
		out_param.default = others[other_count - 1]
		return true
	}
	if other_count != 1 {
		return false
	}
	if out_param.name_count == 0 {
		out_param.types = others[0]
		return true
	}
	if operator_count == 0 {
		return false
	}
	out_param.types = others[0]
	return true
}

// Reads one procedure signature into parts like the generic
// reader: the convention records opaquely, parameters must be
// plain named declarations, results read in order with bare
// types kept typeless, and where clauses and tags stay
// outside.
@(private="package")
resolve_proc_signature :: proc(resolver: ^Resolver, id: syntax.Node_ID, info: ^Sig_Info) -> bool {
	info^ = Sig_Info{}
	type_kids: [10]syntax.Node_ID
	type_count := 0
	for child_node, i in resolver.nodes {
		if child_node.parent != id {
			continue
		}
		if type_count >= len(type_kids) {
			return false
		}
		type_kids[type_count] = syntax.Node_ID(i + 1)
		type_count += 1
	}
	param_list, result_list: syntax.Node_ID
	for i in 0..<type_count {
		child, child_ok := resolve_at(resolver.nodes, type_kids[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Calling_Convention:
			text, text_ok := resolve_text(resolver, child)
			if !text_ok {
				return false
			}
			info.convention = text
		case .Parameter_List:
			if param_list != 0 {
				return false
			}
			param_list = type_kids[i]
		case .Result_List:
			if result_list != 0 {
				return false
			}
			result_list = type_kids[i]
		case .Where_Clause:
			return false
		case .Procedure_Tag_List:
			continue
		}
	}
	if param_list == 0 {
		return false
	}
	param_kids: [128]syntax.Node_ID
	param_count := 0
	for param_node, i in resolver.nodes {
		if param_node.parent != param_list {
			continue
		}
		if param_count >= len(param_kids) {
			return false
		}
		param_kids[param_count] = syntax.Node_ID(i + 1)
		param_count += 1
	}
	if param_count > len(info.params) {
		return false
	}
	for i in 0..<param_count {
		if !resolve_proc_param(resolver, param_kids[i], &info.params[i]) {
			return false
		}
		if info.params[i].name_count == 0 {
			parameter_type, type_ok := resolve_at(resolver.nodes, info.params[i].types)
			if !type_ok { return false }
			info.params[i].names[0] = Sig_Name{text = "", span = parameter_type.span}
			info.params[i].name_count = 1
		}
	}
	info.param_count = param_count
	if result_list == 0 {
		return true
	}
	result_kids: [32]syntax.Node_ID
	result_count := 0
	for result_node, i in resolver.nodes {
		if result_node.parent != result_list {
			continue
		}
		if result_count >= len(result_kids) {
			return false
		}
		result_kids[result_count] = syntax.Node_ID(i + 1)
		result_count += 1
	}
	if result_count > len(info.results) {
		return false
	}
	for i in 0..<result_count {
		result_node, result_ok := resolve_at(resolver.nodes, result_kids[i])
		if !result_ok {
			return false
		}
		if result_node.kind == .Parameter_Declaration {
			if !resolve_proc_param(resolver, result_kids[i], &info.results[i]) {
				return false
			}
			if info.results[i].types == 0 {
				return false
			}
		} else {
			info.results[i] = Sig_Param{types = result_kids[i]}
		}
	}
	info.result_count = result_count
	if result_count == 1 {
		info.result = info.results[0]
		info.has_result = true
	}
	return true
}

// Resolves one procedure signature into a procedure type:
// reads the convention, parameters, and results without
// evaluating defaults, resolves every part type, and mints
// parameter/result scopes holding a variable symbol per name.
// Generic signatures stay outside; any unresolvable part
// fails so the caller defers or reports. Mirrors the type
// half of check_proc_type; default values and stubbed marks
// belong to declaration checking, not resolution.
@(private="package", require_results)
resolve_proc_type :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	if resolve_has_poly(resolver.nodes, id, 0) {
		return resolve_fail(resolver)
	}
	info: Sig_Info
	if !resolve_proc_signature(resolver, id, &info) {
		return resolve_fail(resolver)
	}
	patterns: [32]semantic.Type_ID
	for i in 0..<info.param_count {
		if info.params[i].types == 0 {
			return resolve_fail(resolver)
		}
		param_pattern, param_spec := resolve_node(resolver, info.params[i].types, depth + 1)
		if resolver.error != .None || param_spec != 0 || param_pattern == 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		patterns[i] = param_pattern
	}
	params_scope, params_error := semantic.artifact_scope(resolver.artifact, resolver.scope, .Block)
	if params_error != .None {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	results_scope, results_error := semantic.artifact_scope(resolver.artifact, resolver.scope, .Block)
	if results_error != .None {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	for i in 0..<info.param_count {
		for j in 0..<info.params[i].name_count {
			made, symbol_error := semantic.artifact_symbol(resolver.artifact, info.params[i].names[j].text, params_scope, .Variable, patterns[i], false, info.params[i].names[j].span)
			if symbol_error != .None || made == 0 {
				resolver.error = .Artifact_Failure
				return 0, 0
			}
			if info.params[i].any_int {
				valid, valid_error := semantic.is_any_int_parameter_type(resolver.artifact, patterns[i])
				if valid_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
				if valid {
					if mark_error := semantic.artifact_mark_parameter_any_int(resolver.artifact, made); mark_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
				}
			}
			if info.params[i].no_capture && semantic.pattern_has_poly_var(resolver.artifact, patterns[i], 0) {
				if mark_error := semantic.artifact_mark_parameter_no_capture(resolver.artifact, made); mark_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
			}
			if info.params[i].by_ptr {
				pointer_like, type_error := semantic.is_no_alias_parameter_type(resolver.artifact, patterns[i])
				if type_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
				if !pointer_like {
					if mark_error := semantic.artifact_mark_parameter_by_ptr(resolver.artifact, made); mark_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
				}
			}
			if info.params[i].no_alias {
				valid, valid_error := semantic.is_no_alias_parameter_type(resolver.artifact, patterns[i])
				if valid_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
				if valid {
					if mark_error := semantic.artifact_mark_parameter_no_alias(resolver.artifact, made); mark_error != .None { resolver.error = .Artifact_Failure; return 0, 0 }
				}
			}
		}
	}
	// Result types resolve in the parameter scope, mirroring
	// declarations, so a parameter name shadows an outer type
	// exactly as it does for declared procedures. Each swap
	// restores before any return; failures latch in the
	// resolver.
	outer_scope := resolver.scope
	if info.result_count == 1 {
		if info.result.types == 0 {
			return resolve_fail(resolver)
		}
		resolver.scope = params_scope
		result_pattern, result_spec := resolve_node(resolver, info.result.types, depth + 1)
		resolver.scope = outer_scope
		if resolver.error != .None || result_spec != 0 || result_pattern == 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		repeats := info.result.name_count
		if repeats == 0 {
			repeats = 1
		}
		for j in 0..<repeats {
			result_name := "result"
			result_span := source.Span{}
			if info.result.name_count > 0 {
				result_name = info.result.names[j].text
				result_span = info.result.names[j].span
			}
			made, symbol_error := semantic.artifact_symbol(resolver.artifact, result_name, results_scope, .Variable, result_pattern, false, result_span)
			if symbol_error != .None || made == 0 {
				resolver.error = .Artifact_Failure
				return 0, 0
			}
		}
	} else if info.result_count > 1 {
		for i in 0..<info.result_count {
			if info.results[i].types == 0 {
				return resolve_fail(resolver)
			}
			resolver.scope = params_scope
			part, part_spec := resolve_node(resolver, info.results[i].types, depth + 1)
			resolver.scope = outer_scope
			if resolver.error != .None || part_spec != 0 || part == 0 {
				if resolver.error == .None {
					resolver.error = .Unsupported_Shape
				}
				return 0, 0
			}
			repeats := info.results[i].name_count
			if repeats == 0 {
				repeats = 1
			}
			for j in 0..<repeats {
				result_name := "result"
				result_span := source.Span{}
				if info.results[i].name_count > 0 {
					if j >= len(info.results[i].names) {
						return resolve_fail(resolver)
					}
					result_name = info.results[i].names[j].text
					result_span = info.results[i].names[j].span
				}
				made, symbol_error := semantic.artifact_symbol(resolver.artifact, result_name, results_scope, .Variable, part, false, result_span)
				if symbol_error != .None || made == 0 {
					resolver.error = .Artifact_Failure
					return 0, 0
				}
			}
		}
	}
	made, made_error := semantic.artifact_proc(resolver.artifact, params_scope, results_scope, info.convention)
	if made_error != .None || made == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	return made, 0
}

// Reports whether a type subtree declares a `$` variable. Struct
// fields never mint: polymorphic aggregates stay outside generic
// signatures, so any `$` fails the struct shape without findings.
// Detection scans children without a collection cap: a wide list
// must never misreport as polymorphic, since that silently reroutes
// shapes whose own checks handle any width. Collection limits live
// with the resolving callers, which keep the unchecked path past
// RESOLVE_CHILDREN children.
// Resolves one `bit_set` element domain the way `resolve_node`
// resolves identifiers: the `Type_Parameters` holder carries
// the domain alone or the domain plus an explicit backing
// behind its separator, while range domains keep the unchecked
// path. The domain must name a declared enum type and the
// backing a sized integer type; anything else fails the
// construction and the caller defers or reports. Widths
// measure against the resolver's explicit target description
// with transient temporaries on the resolver scratch.
@(private="package", require_results)
resolve_bit_set_type :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	children, count, children_ok := resolve_children(resolver.nodes, id)
	holder: syntax.Node_ID
	found := 0
	if children_ok {
		for i := 0; i < count; i += 1 {
			child, child_ok := resolve_at(resolver.nodes, children[i])
			if !child_ok || child.kind == .Operator {
				continue
			}
			holder = children[i]
			found += 1
		}
	}
	if !children_ok || found != 1 {
		return resolve_fail(resolver)
	}
	domain_children, domain_count, domain_ok := resolve_children(resolver.nodes, holder)
	if !domain_ok {
		return resolve_fail(resolver)
	}
	parts: [2]syntax.Node_ID
	part_count := 0
	parts_ok := true
	for i := 0; i < domain_count; i += 1 {
		part, part_ok := resolve_at(resolver.nodes, domain_children[i])
		if !part_ok {
			parts_ok = false
			break
		}
		if part.kind == .Operator {
			continue
		}
		if part_count >= len(parts) {
			parts_ok = false
			break
		}
		parts[part_count] = domain_children[i]
		part_count += 1
	}
	// Exactly the domain, or the domain plus an explicit
	// backing behind its separator; anything else (empty or
	// crowded holders) keeps the unchecked path.
	if !parts_ok || (part_count != 1 && part_count != 2) {
		return resolve_fail(resolver)
	}
	if part_count == 2 && domain_count != part_count + 1 {
		return resolve_fail(resolver)
	}
	// Range form resolves its literal bounds separately; the
	// domain path below stays enum-only.
	if range_id, range_ok := resolve_unwrap_range(resolver.nodes, parts[0]); range_ok {
		return resolve_bit_set_range(resolver, range_id, parts[1:part_count], depth)
	}
	domain, domain_spec := resolve_node(resolver, parts[0], depth + 1)
	if resolver.error != .None || domain_spec != 0 {
		if resolver.error == .None {
			resolver.error = .Unsupported_Shape
		}
		return 0, 0
	}
	backing: semantic.Type_ID
	if part_count == 2 {
		made_backing, backing_spec := resolve_node(resolver, parts[1], depth + 1)
		if resolver.error != .None || backing_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		backing = made_backing
	}
	made, made_error := semantic.artifact_bit_set(resolver.artifact, domain, backing, 0, 0, false, resolver.description, resolver.scratch)
	if made_error != .None || made == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	return made, 0
}

// Unwraps one node through parentheses to a range expression,
// answering its ID. Anything else answers unhappy without
// latching, so callers keep their own path.
@(private="package", require_results)
resolve_unwrap_range :: proc(nodes: []syntax.Node, id: syntax.Node_ID) -> (syntax.Node_ID, bool) {
	current := id
	for _ in 0..=8 {
		node, node_ok := resolve_at(nodes, current)
		if !node_ok {
			return 0, false
		}
		if node.kind == .Range_Expression {
			return current, true
		}
		if node.kind != .Parenthesized_Expression {
			return 0, false
		}
		children, count, children_ok := resolve_children(nodes, current)
		if !children_ok || count != 1 {
			return 0, false
		}
		child, child_ok := resolve_at(nodes, children[0])
		if !child_ok || child.kind == .Operator {
			return 0, false
		}
		current = children[0]
	}
	return 0, false
}

// Resolves a range-form bit set from its range node plus an
// optional backing part: literal integer bounds mint bound
// constants while anything else keeps the unchecked path, matching
// sized arrays with non-literal counts. The operator decides
// exclusivity; unexpected operators fail the shape.
@(private="package")
resolve_bit_set_range :: proc(resolver: ^Resolver, range_id: syntax.Node_ID, backing_parts: []syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	kids, count, kids_ok := resolve_children(resolver.nodes, range_id)
	if !kids_ok {
		return resolve_fail(resolver)
	}
	bounds: [2]syntax.Node_ID
	bound_count := 0
	operator: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		part, part_ok := resolve_at(resolver.nodes, kids[i])
		if !part_ok {
			return resolve_fail(resolver)
		}
		if part.kind == .Operator {
			if operator != 0 {
				return resolve_fail(resolver)
			}
			operator = kids[i]
			continue
		}
		if bound_count >= len(bounds) {
			return resolve_fail(resolver)
		}
		bounds[bound_count] = kids[i]
		bound_count += 1
	}
	if bound_count != 2 || operator == 0 {
		return resolve_fail(resolver)
	}
	op_node, op_ok := resolve_at(resolver.nodes, operator)
	if !op_ok {
		return resolve_fail(resolver)
	}
	op_text, op_text_ok := resolve_text(resolver, op_node)
	if !op_text_ok {
		return resolve_fail(resolver)
	}
	exclusive := false
	if op_text == "..<" {
		exclusive = true
	} else if op_text != "..=" {
		return resolve_fail(resolver)
	}
	constants: [2]semantic.Constant_ID
	for b := 0; b < 2; b += 1 {
		bound_node, bound_ok := resolve_at(resolver.nodes, bounds[b])
		if !bound_ok {
			return resolve_fail(resolver)
		}
		bound_text, text_ok := resolve_text(resolver, bound_node)
		if !text_ok || len(bound_text) == 0 {
			return resolve_fail(resolver)
		}
		made, made_error := semantic.artifact_constant_integer(resolver.artifact, 0, bound_text)
		if made_error != .None || made == 0 {
			return resolve_fail(resolver)
		}
		constants[b] = made
	}
	backing: semantic.Type_ID
	if len(backing_parts) > 1 {
		return resolve_fail(resolver)
	}
	if len(backing_parts) == 1 {
		made_backing, backing_spec := resolve_node(resolver, backing_parts[0], depth + 1)
		if resolver.error != .None || backing_spec != 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		backing = made_backing
	}
	made, made_error := semantic.artifact_bit_set(resolver.artifact, 0, backing, constants[0], constants[1], exclusive, resolver.description, resolver.scratch)
	if made_error != .None || made == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	return made, 0
}

@(private="package")
resolve_has_poly :: proc(nodes: []syntax.Node, id: syntax.Node_ID, depth: int) -> bool {
	if depth > RESOLVE_DEPTH {
		return true
	}
	node, node_ok := resolve_at(nodes, id)
	if !node_ok {
		return true
	}
	if node.kind == .Polymorphic_Type {
		return true
	}
	for child, i in nodes {
		if child.parent != id {
			continue
		}
		if resolve_has_poly(nodes, syntax.Node_ID(i + 1), depth + 1) {
			return true
		}
	}
	return false
}

// Resolves a `struct {...}` literal to an aggregate type over one
// member scope holding a variable symbol per named field. Field
// types resolve recursively, so nested aggregates work; a trailing
// literal tag rides along unexamined. Parameterized, where-claused,
// and tagged aggregates, `using` and unnamed fields, defaulted
// fields, duplicate names, and `$` variables fail the shape without
// findings.
@(private="package", require_results)
resolve_struct_type :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	if resolve_has_poly(resolver.nodes, id, 0) {
		return resolve_fail(resolver)
	}
	fields, fields_ok := resolve_struct_fields(resolver, id)
	if !fields_ok {
		return resolve_fail(resolver)
	}
	members, scope_error := semantic.artifact_scope(resolver.artifact, resolver.scope, .Block)
	if scope_error != .None || members == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	items, count, items_ok := resolve_children(resolver.nodes, fields)
	if !items_ok {
		return resolve_fail(resolver)
	}
	for i := 0; i < count; i += 1 {
		if !resolve_struct_field(resolver, items[i], members, depth) {
			return 0, 0
		}
	}
	structure, struct_error := semantic.artifact_struct(resolver.artifact, members)
	if struct_error != .None || structure == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	return structure, 0
}

// Resolves a `union {...}` literal to an aggregate type over one
// member scope holding a blank variable symbol per variant type.
// Variant types resolve recursively, so nested aggregates work.
// The default and no-nil header policies are stored with the type.
@(private="package", require_results)
resolve_union_type :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (pattern, spec: semantic.Type_ID) {
	if resolve_has_poly(resolver.nodes, id, 0) {
		return resolve_fail(resolver)
	}
	children, count, children_ok := resolve_children(resolver.nodes, id)
	if !children_ok {
		return resolve_fail(resolver)
	}
	list: syntax.Node_ID
	tags := semantic.Aggregate_Tags{}
	for i := 0; i < count; i += 1 {
		child, child_ok := resolve_at(resolver.nodes, children[i])
		if !child_ok {
			return resolve_fail(resolver)
		}
		#partial switch child.kind {
		case .Operator:
		case .Aggregate_Tag_List:
			tag_nodes, tag_count, tag_ok := resolve_children(resolver.nodes, children[i])
			if !tag_ok { return resolve_fail(resolver) }
			for j := 0; j < tag_count; j += 1 {
				tag, got_tag := resolve_at(resolver.nodes, tag_nodes[j])
				if !got_tag || tag.kind != .Aggregate_Tag { return resolve_fail(resolver) }
				parts, part_count, parts_ok := resolve_children(resolver.nodes, tag_nodes[j])
				if !parts_ok || part_count != 2 { return resolve_fail(resolver) }
				name, got_name := resolve_at(resolver.nodes, parts[1])
				if !got_name || name.kind != .Name { return resolve_fail(resolver) }
				spelling, got_text := resolve_text(resolver, name)
				if !got_text || spelling != "no_nil" { return resolve_fail(resolver) }
				tags.no_nil = true
			}
		case .Field_List:
			if list != 0 {
				return resolve_fail(resolver)
			}
			list = children[i]
		case:
			return resolve_fail(resolver)
		}
	}
	if list == 0 {
		return resolve_fail(resolver)
	}
	members, scope_error := semantic.artifact_scope(resolver.artifact, resolver.scope, .Block)
	if scope_error != .None || members == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	items, item_count, items_ok := resolve_children(resolver.nodes, list)
	if !items_ok {
		return resolve_fail(resolver)
	}
	for i := 0; i < item_count; i += 1 {
		item, item_ok := resolve_at(resolver.nodes, items[i])
		if !item_ok || item.kind == .Operator {
			return resolve_fail(resolver)
		}
		variant, variant_spec := resolve_node(resolver, items[i], depth + 1)
		if resolver.error != .None || variant_spec != 0 || variant == 0 {
			if resolver.error == .None {
				resolver.error = .Unsupported_Shape
			}
			return 0, 0
		}
		_, symbol_error := semantic.artifact_symbol(resolver.artifact, "_", members, .Variable, variant, false, item.span)
		if symbol_error != .None {
			resolver.error = .Artifact_Failure
			return 0, 0
		}
	}
	made, made_error := semantic.artifact_union(resolver.artifact, members)
	if made_error != .None || made == 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	text: [1024]u8
	found, policy_error := semantic.attach_aggregate_policy(resolver.artifact, made, tags, {}, messages[:], labels[:], text[:])
	if policy_error != .None || found != 0 {
		resolver.error = .Artifact_Failure
		return 0, 0
	}
	return made, 0
}

// Answers the field list of a struct literal: exactly one brace
// region holding the declarations, with no parameter list, where
// clause, or aggregate tags. Anything else fails the shape.
@(private="package", require_results)
resolve_struct_fields :: proc(resolver: ^Resolver, id: syntax.Node_ID) -> (fields: syntax.Node_ID, ok: bool) {
	children, count, children_ok := resolve_children(resolver.nodes, id)
	if !children_ok {
		return 0, false
	}
	found: syntax.Node_ID
	for i := 0; i < count; i += 1 {
		child, child_ok := resolve_at(resolver.nodes, children[i])
		if !child_ok {
			return 0, false
		}
		#partial switch child.kind {
		case .Operator, .Type_Region:
			continue
		case .Field_List:
			if found != 0 {
				return 0, false
			}
			found = children[i]
		case:
			return 0, false
		}
	}
	if found == 0 {
		return 0, false
	}
	return found, true
}

// Resolves one struct field declaration into the member scope: one
// variable symbol per name sharing the resolved field type. Names
// arrive as a name list, the type follows the colon, and an optional
// trailing literal tag is ignored.
@(private="package", require_results)
resolve_struct_field :: proc(resolver: ^Resolver, list: syntax.Node_ID, members: semantic.Scope_ID, depth: int) -> bool {
	node, node_ok := resolve_at(resolver.nodes, list)
	if !node_ok || node.kind != .Field_Declaration {
		return false
	}
	children, count, children_ok := resolve_children(resolver.nodes, list)
	if !children_ok {
		return false
	}
	names: syntax.Node_ID
	field_type: syntax.Node_ID
	extra := 0
	for i := 0; i < count; i += 1 {
		child, child_ok := resolve_at(resolver.nodes, children[i])
		if !child_ok {
			return false
		}
		#partial switch child.kind {
		case .Operator:
			text, text_ok := resolve_text(resolver, child)
			if !text_ok || text != ":" {
				return false
			}
		case .Name_List:
			if names != 0 {
				return false
			}
			names = children[i]
		case .Literal_Expression:
			extra += 1
		case:
			if field_type != 0 {
				return false
			}
			field_type = children[i]
		}
	}
	if names == 0 || field_type == 0 || extra > 1 {
		return false
	}
	type, type_spec := resolve_node(resolver, field_type, depth + 1)
	if resolver.error != .None || type_spec != 0 || type == 0 {
		if resolver.error == .None {
			resolver.error = .Unsupported_Shape
		}
		return false
	}
	name_kids, name_count, names_ok := resolve_children(resolver.nodes, names)
	if !names_ok || name_count == 0 {
		return false
	}
	for i := 0; i < name_count; i += 1 {
		name_node, name_ok := resolve_at(resolver.nodes, name_kids[i])
		if !name_ok || name_node.kind != .Name {
			return false
		}
		name, text_ok := resolve_text(resolver, name_node)
		if !text_ok || len(name) == 0 {
			return false
		}
		existing, lookup_error := semantic.lookup_name(resolver.artifact, members, name)
		if lookup_error == .None && existing != 0 {
			return false
		}
		if lookup_error != .None && lookup_error != .Unresolved {
			resolver.error = .Artifact_Failure
			return false
		}
		_, symbol_error := semantic.artifact_symbol(resolver.artifact, name, members, .Variable, type, false, name_node.span)
		if symbol_error != .None {
			resolver.error = .Artifact_Failure
			return false
		}
	}
	return true
}

// Answers one non-operator child and its own spec, if any:
// pointer elements demand exactly one; slice elements take the
// last child after their header holder.
@(private="package")
resolve_composite_element :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int, single: bool) -> (element, spec: semantic.Type_ID) {
	children, count, children_ok := resolve_children(resolver.nodes, id)
	picked: syntax.Node_ID
	found := 0
	if children_ok {
		for i := 0; i < count; i += 1 {
			child, child_ok := resolve_at(resolver.nodes, children[i])
			if !child_ok || child.kind == .Operator {
				continue
			}
			picked = children[i]
			found += 1
		}
	}
	if !children_ok || found == 0 || (single && found != 1) {
		if resolver.error == .None {
			resolver.error = .Unsupported_Shape
		}
		return 0, 0
	}
	return resolve_node(resolver, picked, depth + 1)
}

// Answers the header holder plus the resolved trailing element:
// array counts and map keys with their value types.
@(private="package")
resolve_headered_element :: proc(resolver: ^Resolver, id: syntax.Node_ID, depth: int) -> (parameters: syntax.Node_ID, element, spec: semantic.Type_ID, ok: bool) {
	children, count, children_ok := resolve_children(resolver.nodes, id)
	holder: syntax.Node_ID
	last: syntax.Node_ID
	found := 0
	if children_ok {
		for i := 0; i < count; i += 1 {
			child, child_ok := resolve_at(resolver.nodes, children[i])
			if !child_ok || child.kind == .Operator {
				continue
			}
			if found == 0 {
				holder = children[i]
			}
			last = children[i]
			found += 1
		}
	}
	if !children_ok || found != 2 {
		return 0, 0, 0, false
	}
	made, made_spec := resolve_node(resolver, last, depth + 1)
	if resolver.error != .None {
		return 0, 0, 0, false
	}
	return holder, made, made_spec, true
}
