package semantic

import "../target"

// Semantic type identity and construction for builtins, aliases, distinct
// bindings, and composites. Constructors always mint fresh IDs; nothing is
// interned. Identity has two layers: type_identity resolves transparent
// aliases to a canonical ID (an alias prints and behaves as its
// underlying type, as the reference shows), while types_equal compares
// canonical structure, so two separately built `^int` values are equal but
// two `distinct int` bindings never are. Reserved named types permit
// references through indirection before their bases are complete.
// Machine-sized integers store bits 0 with their signedness;
// the nominal `uintptr` spelling stores the reserved `UINTPTR_BITS`
// width instead so structural identity keeps it distinct from `uint`.
// integer_width resolves both against an explicit target description
// and never the host. Aggregates and procedure types arrive with member
// and signature storage.

// Reserved integer width naming the unsigned `uintptr` spelling, structurally
// distinct from `uint`. Width helpers resolve it to the target pointer width;
// renderers name it `uintptr`.
UINTPTR_BITS :: u16(max(u16))

@(require_results)
artifact_integer :: proc(artifact: Artifact, signed: bool, bits: u16) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	return append_type(data, Type_Info{kind = .Integer, bits = bits, signed = signed})
}

// Mints the nominal `uintptr` spelling: an unsigned pointer-sized
// integer structurally distinct from `uint`, so `uint` answers never
// satisfy `uintptr` goals and mismatches name `uintptr`. Width,
// layout, cast, and conversion helpers treat it as an integer of
// target pointer width; only renderers and identity see the reserved
// width.
@(require_results)
artifact_uintptr :: proc(artifact: Artifact) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	return append_type(data, Type_Info{kind = .Integer, bits = UINTPTR_BITS, signed = false})
}

@(require_results)
artifact_float :: proc(artifact: Artifact, bits: u16) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if bits != 16 && bits != 32 && bits != 64 {
		return 0, .Invalid_Kind
	}
	return append_type(data, Type_Info{kind = .Float, bits = bits})
}

@(require_results)
artifact_alias :: proc(artifact: Artifact, target: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if target == 0 || u64(target) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Alias, elem_a = target})
}

@(require_results)
artifact_distinct :: proc(artifact: Artifact, target: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if target == 0 || u64(target) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Distinct, elem_a = target})
}

// Mints a fresh polymorphic type variable pooling its declared `$`
// name. Every mint is a distinct variable: identity is the Type_ID,
// so two identically named variables from separate declarations
// never compare equal.
@(require_results)
artifact_poly :: proc(artifact: Artifact, name: string) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if len(name) == 0 || u64(len(data.pool)) + u64(len(name)) > u64(max(u32)) {
		return 0, .Invalid_Kind if len(name) == 0 else .Too_Large
	}
	if reserve(&data.pool, len(data.pool) + len(name)) != nil {
		return 0, .Allocation_Failed
	}
	off := u32(len(data.pool))
	append(&data.pool, name)
	return append_type(data, Type_Info{kind = .Poly, poly_off = off, poly_len = u32(len(name))})
}

// Reads a variable's declared `$` name pooled at construction. The
// view borrows the pool and stays valid until the next append.
@(require_results)
poly_name :: proc(artifact: Artifact, id: Type_ID) -> (string, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", data_error
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return "", .Invalid_Type
	}
	info := data.types[int(id) - 1]
	if info.kind != .Poly {
		return "", .Invalid_Kind
	}
	if u64(info.poly_off) + u64(info.poly_len) > u64(len(data.pool)) || info.poly_len == 0 {
		return "", .Dangling_Reference
	}
	return string(data.pool[info.poly_off:info.poly_off + info.poly_len]), .None
}

@(require_results)
artifact_pointer :: proc(artifact: Artifact, elem: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if elem == 0 || u64(elem) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Pointer, elem_a = elem})
}

@(require_results)
artifact_multi_pointer :: proc(artifact: Artifact, elem: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if elem == 0 || u64(elem) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Multi_Pointer, elem_a = elem})
}

@(require_results)
artifact_slice :: proc(artifact: Artifact, elem: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if elem == 0 || u64(elem) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Slice, elem_a = elem})
}

@(require_results)
artifact_array :: proc(artifact: Artifact, elem: Type_ID, count: u64) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if elem == 0 || u64(elem) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Array, elem_a = elem, count = count})
}

@(require_results)
artifact_matrix :: proc(artifact: Artifact, elem: Type_ID, rows, cols: u64) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if elem == 0 || u64(elem) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Matrix, elem_a = elem, rows = rows, cols = cols})
}

@(require_results)
artifact_map :: proc(artifact: Artifact, key, value: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if key == 0 || u64(key) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	if value == 0 || u64(value) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	return append_type(data, Type_Info{kind = .Map, elem_a = key, elem_b = value})
}

// Builds an aggregate over a member scope whose field symbols may be
// appended before or after the type itself: the type ID exists first, so
// a field can point back through a pointer without any forward reference.
// Field names, duplicates, and lookup reuse the scope machinery, including
// SEM001 for clashing fields. Nominal recursion through type-name symbols
// resolves at checking time once members exist.
@(require_results)
artifact_struct :: proc(artifact: Artifact, members: Scope_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if members == 0 || u64(members) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	return append_type(data, Type_Info{kind = .Struct, members = members})
}

@(require_results)
artifact_union :: proc(artifact: Artifact, members: Scope_ID) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if members == 0 || u64(members) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	return append_type(data, Type_Info{kind = .Union, members = members})
}

// Builds a procedure type over parameter and result scopes holding the
// ordered parameter and result symbols. Convention names record opaquely
// into the text pool with an empty convention meaning unspecified; which
// spellings are valid is checking policy, not construction.
@(require_results)
artifact_proc :: proc(artifact: Artifact, params, results: Scope_ID, convention: string) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if params == 0 || u64(params) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	if results == 0 || u64(results) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	if u64(len(data.pool)) + u64(len(convention)) > u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.pool, len(data.pool) + len(convention)) != nil {
		return 0, .Allocation_Failed
	}
	off := u32(len(data.pool))
	append(&data.pool, convention)
	return append_type(data, Type_Info{kind = .Proc, params = params, results = results, conv_off = off, conv_len = u32(len(convention))})
}

// Follows transparent aliases to the canonical type. Distinct bindings,
// poly variables, pointers, and everything else are already canonical.
// Alias chains strictly decrease by construction; the iteration cap
// only guards corrupted storage.
@(require_results)
type_identity :: proc "contextless" (artifact: Artifact, id: Type_ID) -> (Type_ID, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	current := id
	for i in 0..=len(data.types) {
		info := data.types[int(current) - 1]
		if info.kind != .Alias {
			return current, .None
		}
		if info.elem_a == 0 || u64(info.elem_a) > u64(len(data.types)) || u64(info.elem_a) >= u64(current) {
			return 0, .Dangling_Reference
		}
		current = info.elem_a
		_ = i
	}
	return 0, .Dangling_Reference
}

// Compares canonical structure. Separately built identical composites are
// equal; distinct bindings with the same target are not.
@(require_results)
types_equal :: proc "contextless" (artifact: Artifact, a, b: Type_ID) -> (bool, Error) {
	a_id, a_error := type_identity(artifact, a)
	if a_error != .None {
		return false, a_error
	}
	b_id, b_error := type_identity(artifact, b)
	if b_error != .None {
		return false, b_error
	}
	if a_id == b_id {
		return true, .None
	}
	data, _ := artifact_data(artifact)
	return equal_infos(data, a_id, b_id, data.types[int(a_id) - 1], data.types[int(b_id) - 1]), .None
}

// Compares procedure shapes for overload duplication: parameter
// and result types in order, ignoring parameter names, defaults,
// and calling conventions, with any polymorphic variable equal
// to any other. Aliases resolve through identity; non-procedure
// and overfull legacy shapes answer unequal, while zero inputs fail.
@(require_results)
proc_shape_match :: proc "contextless" (artifact: Artifact, a, b: Type_ID) -> (params, results: bool, error: Error) {
	a_id, a_error := type_identity(artifact, a)
	if a_error != .None {
		return false, false, a_error
	}
	b_id, b_error := type_identity(artifact, b)
	if b_error != .None {
		return false, false, b_error
	}
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return false, false, data_error
	}
	if a_id == 0 || b_id == 0 || u64(a_id) > u64(len(data.types)) || u64(b_id) > u64(len(data.types)) {
		return false, false, .None
	}
	a_info := data.types[int(a_id) - 1]
	b_info := data.types[int(b_id) - 1]
	if a_info.kind != .Proc || b_info.kind != .Proc {
		return false, false, .None
	}
	if a_info.retained_proc && b_info.retained_proc {
		return retained_proc_scope_equal(data, a_info.params, b_info.params, true),
		       retained_proc_scope_equal(data, a_info.results, b_info.results, true), .None
	}
	params = match_scope_shapes(data, a_info.params, b_info.params)
	results = match_scope_shapes(data, a_info.results, b_info.results)
	return params, results, .None
}

// Compares one parameter or result list in symbol order. Missing
// types and overfull lists fail closed.
@(private="package", require_results)
match_scope_shapes :: proc "contextless" (data: ^Artifact_Data, x, y: Scope_ID) -> bool {
	a: [32]Type_ID
	b: [32]Type_ID
	a_count := 0
	for symbol in data.symbols {
		if symbol.scope != x {
			continue
		}
		if a_count >= len(a) || symbol.type == 0 {
			return false
		}
		a[a_count] = symbol.type
		a_count += 1
	}
	b_count := 0
	for symbol in data.symbols {
		if symbol.scope != y {
			continue
		}
		if b_count >= len(b) || symbol.type == 0 {
			return false
		}
		b[b_count] = symbol.type
		b_count += 1
	}
	if a_count != b_count {
		return false
	}
	for i in 0..<a_count {
		if !shape_equal(data, a[i], b[i]) {
			return false
		}
	}
	return true
}

@(private="package", require_results)
single_element_type :: proc "contextless" (kind: Type_Kind) -> bool {
	#partial switch kind {
	case .Pointer, .Multi_Pointer, .SOA_Pointer, .Slice, .Dynamic_Array,
	     .Array, .SIMD, .Fixed_Dynamic_Array, .Matrix:
		return true
	}
	return false
}

@(private="package", require_results)
value_chain_type :: proc "contextless" (kind: Type_Kind) -> bool {
	return single_element_type(kind) || kind == .Enumerated_Array || kind == .Map
}

@(private="package", require_results)
single_element_attributes_equal :: proc "contextless" (a, b: Type_Info) -> bool {
	#partial switch a.kind {
	case .Array, .SIMD, .Fixed_Dynamic_Array:
		return a.count == b.count
	case .Matrix:
		return a.rows == b.rows && a.cols == b.cols && a.matrix_row_major == b.matrix_row_major
	}
	return true
}

// Compares canonical structure with polymorphic variables equal
// to each other and nominal types identical only by identity.
// Corrupted references fail closed.
@(private="package", require_results)
shape_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Type_ID) -> bool {
	left, right := a, b
	a_id, b_id: Type_ID
	a_info, b_info: Type_Info
	for {
		a_ok, b_ok: bool
		a_id, a_ok = canonical_id(data, left)
		if !a_ok {return false}
		b_id, b_ok = canonical_id(data, right)
		if !b_ok {return false}
		if a_id == b_id {return true}
		a_info = data.types[int(a_id) - 1]
		b_info = data.types[int(b_id) - 1]
		if a_info.kind != b_info.kind || !value_chain_type(a_info.kind) {
			break
		}
		if !single_element_attributes_equal(a_info, b_info) {return false}
		if a_info.kind == .Enumerated_Array {
			if a_info.count != b_info.count || a_info.retained_enum_array_sparse != b_info.retained_enum_array_sparse ||
			   a_info.elem_b == 0 || u64(a_info.elem_b) >= u64(a_id) ||
			   b_info.elem_b == 0 || u64(b_info.elem_b) >= u64(b_id) ||
			   !shape_equal(data, a_info.elem_b, b_info.elem_b) {return false}
		}
		if a_info.kind == .Map {
			if a_info.elem_a == 0 || u64(a_info.elem_a) >= u64(a_id) ||
			   b_info.elem_a == 0 || u64(b_info.elem_a) >= u64(b_id) ||
			   !shape_equal(data, a_info.elem_a, b_info.elem_a) {return false}
			left, right = a_info.elem_b, b_info.elem_b
		} else {
			left, right = a_info.elem_a, b_info.elem_a
		}
		if left == 0 || u64(left) >= u64(a_id) || right == 0 || u64(right) >= u64(b_id) {return false}
	}
	if a_info.kind == .Poly && b_info.kind == .Poly {
		return true
	}
	if a_info.kind != b_info.kind {
		if a_info.kind == .Basic || b_info.kind == .Basic {
			basic := retained_legacy_basic(a_info)
			return basic != .Invalid && basic == retained_legacy_basic(b_info)
		}
		return false
	}
	switch a_info.kind {
	case .Basic:
		return a_info.basic == b_info.basic
	case .Invalid, .Void, .String, .Any, .CString, .Typeid, .Raw_Pointer:
		return true
	case .Boolean:
		return a_info.bits == b_info.bits
	case .Integer:
		return a_info.bits == b_info.bits && a_info.signed == b_info.signed
	case .Float:
		return a_info.bits == b_info.bits
	case .Pointer, .Multi_Pointer, .SOA_Pointer, .Slice, .Dynamic_Array,
	     .Array, .SIMD, .Fixed_Dynamic_Array, .Matrix:
		return false
	case .Enumerated_Array:
		return a_info.count == b_info.count && a_info.retained_enum_array_sparse == b_info.retained_enum_array_sparse &&
		       shape_equal(data, a_info.elem_a, b_info.elem_a) &&
		       shape_equal(data, a_info.elem_b, b_info.elem_b)
	case .Map:
		return shape_equal(data, a_info.elem_a, b_info.elem_a) && shape_equal(data, a_info.elem_b, b_info.elem_b)
	case .Proc:
		a_conv, a_conv_ok := conv_canonical(data, a_info.conv_off, a_info.conv_len)
		b_conv, b_conv_ok := conv_canonical(data, b_info.conv_off, b_info.conv_len)
		if !a_conv_ok || !b_conv_ok || a_conv != b_conv {return false}
		if a_info.retained_proc_diverging != b_info.retained_proc_diverging {return false}
		if a_info.retained_proc_optional != b_info.retained_proc_optional {return false}
		if a_info.retained_proc && b_info.retained_proc {
			return a_info.retained_proc_variadic == b_info.retained_proc_variadic &&
			       a_info.retained_proc_c_vararg == b_info.retained_proc_c_vararg &&
			       retained_proc_scope_equal(data, a_info.params, b_info.params, true) &&
			       retained_proc_scope_equal(data, a_info.results, b_info.results, true)
		}
		return match_scope_shapes(data, a_info.params, b_info.params) && match_scope_shapes(data, a_info.results, b_info.results)
	case .Struct:
		return retained_struct_members_equal(data, a_id, b_id, a_info, b_info, true)
	case .Union:
		return retained_union_equal(data, a_id, b_id, a_info, b_info, true)
	case .Enum:
		return retained_enum_equal(data, a_id, b_id, a_info, b_info)
	case .Bit_Field:
		return retained_bit_field_equal(data, a_id, b_id, a_info, b_info, true)
	case .Tuple:
		return retained_tuple_equal(data, a_id, b_id, true)
	case .Bit_Set:
		return a_info.retained_bit_set && b_info.retained_bit_set && equal_infos(data, a_id, b_id, a_info, b_info)
	case .Alias, .Distinct, .Poly:
		return false
	}
	return false
}

// Compares procedure types structurally: parameter and result
// shapes in order plus the normalized calling convention.
// Separately declared identical signatures are mutually
// assignable and comparable; differing conventions are not.
// Corrupted convention references fail closed.
@(private="package", require_results)
proc_types_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Type_Info) -> bool {
	if !match_scope_shapes(data, a.params, b.params) {
		return false
	}
	if !match_scope_shapes(data, a.results, b.results) {
		return false
	}
	a_conv, a_ok := conv_canonical(data, a.conv_off, a.conv_len)
	if !a_ok {
		return false
	}
	b_conv, b_ok := conv_canonical(data, b.conv_off, b.conv_len)
	if !b_ok {
		return false
	}
	return a_conv == b_conv
}

// Normalizes one stored calling convention for identity: the
// stored quoting strips, then the default spellings collapse
// exactly as the renderer spells them, so `proc` and
// `proc "odin"` compare equal while `"c"` stays distinct.
@(private="package", require_results)
conv_canonical :: proc "contextless" (data: ^Artifact_Data, off, length: u32) -> (string, bool) {
	if length == 0 {
		return "", true
	}
	if u64(off) + u64(length) > u64(len(data.pool)) {
		return "", false
	}
	stored := string(data.pool[off:off + length])
	inner := stored
	if len(inner) >= 2 && inner[0] == '"' && inner[len(inner) - 1] == '"' {
		inner = inner[1:len(inner) - 1]
	}
	if inner == "odin" {
		inner = ""
	} else if inner == "c" {
		inner = "cdecl"
	}
	return inner, true
}

// Resolves an integer type to its width in bits against an explicit target
// description. Bits 0 denote the machine integer; `UINTPTR_BITS` denotes
// the pointer width. Missing widths are a misconfigured target, never the host.
@(require_results)
integer_width :: proc "contextless" (info: Type_Info, description: target.Description) -> (u16, Error) {
	if info.kind != .Integer {
		return 0, .Invalid_Type
	}
	if info.bits == 0 {
		width := u32(description.layout.int_size) * 8
		if width == 0 || width > u32(max(u16)) {return 0, .Invalid_Kind}
		return u16(width), .None
	}
	if info.bits != UINTPTR_BITS {return info.bits, .None}
	if description.pointer_bits == 0 {
		return 0, .Invalid_Kind
	}
	return description.pointer_bits, .None
}

@(private="package", require_results)
equal_infos :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info) -> bool {
	if a.kind != b.kind {
		if a.kind == .Basic || b.kind == .Basic {
			basic := retained_legacy_basic(a)
			return basic != .Invalid && basic == retained_legacy_basic(b)
		}
		return false
	}
	switch a.kind {
	case .Basic:
		return a.basic == b.basic
	case .Void, .String, .Any, .CString, .Typeid, .Raw_Pointer:
		return true
	case .Boolean:
		return a.bits == b.bits
	case .Integer:
		return a.bits == b.bits && a.signed == b.signed
	case .Float:
		return a.bits == b.bits
	case .Distinct:
		return false
	case .Poly:
		return false
	case .Alias:
		return a.elem_a == b.elem_a
	case .Pointer, .Multi_Pointer, .SOA_Pointer, .Slice, .Dynamic_Array:
		return operands_equal(data, a.elem_a, b.elem_a)
	case .Array, .SIMD, .Fixed_Dynamic_Array:
		return a.count == b.count && operands_equal(data, a.elem_a, b.elem_a)
	case .Enumerated_Array:
		return operands_equal(data, a_id, b_id)
	case .Matrix:
		return a.rows == b.rows && a.cols == b.cols &&
		       a.matrix_row_major == b.matrix_row_major && operands_equal(data, a.elem_a, b.elem_a)
	case .Map:
		return operands_equal(data, a_id, b_id)
	case .Struct:
		return retained_struct_members_equal(data, a_id, b_id, a, b, false)
	case .Union:
		return retained_union_equal(data, a_id, b_id, a, b, false)
	case .Proc:
		if a.retained_proc || b.retained_proc {return retained_proc_equal(data, a, b)}
		return proc_types_equal(data, a, b)
	case .Enum:
		return retained_enum_equal(data, a_id, b_id, a, b)
	case .Bit_Field:
		return retained_bit_field_equal(data, a_id, b_id, a, b, false)
	case .Tuple:
		return retained_tuple_equal(data, a_id, b_id, false)
	case .Bit_Set:
		if a.retained_bit_set_range || b.retained_bit_set_range {
			return a.retained_bit_set_range && b.retained_bit_set_range &&
			       a.retained_bit_set_lower == b.retained_bit_set_lower &&
			       a.retained_bit_set_upper == b.retained_bit_set_upper &&
			       operands_equal(data, a.elem_a, b.elem_a) && operands_equal(data, a.elem_b, b.elem_b)
		}
		if a.elem_a != 0 || b.elem_a != 0 {
			return operands_equal(data, a.elem_a, b.elem_a) && operands_equal(data, a.elem_b, b.elem_b) && a.count == b.count
		}
		return a.count == b.count && bit_ranges_equal(data, a_id, b_id)
	case .Invalid:
		return false
	}
	return false
}

@(private="package", require_results)
operands_equal :: proc "contextless" (data: ^Artifact_Data, a, b: Type_ID) -> bool {
	left, right := a, b
	for {
		if left == right {return true}
		a_id, a_ok := canonical_id(data, left)
		b_id, b_ok := canonical_id(data, right)
		if !a_ok || !b_ok {return false}
		if a_id == b_id {return true}
		a_info := data.types[int(a_id) - 1]
		b_info := data.types[int(b_id) - 1]
		if a_info.kind != b_info.kind || !value_chain_type(a_info.kind) {
			return equal_infos(data, a_id, b_id, a_info, b_info)
		}
		if !single_element_attributes_equal(a_info, b_info) {return false}
		if a_info.kind == .Enumerated_Array {
			if a_info.count != b_info.count || a_info.retained_enum_array_sparse != b_info.retained_enum_array_sparse ||
			   a_info.elem_b == 0 || u64(a_info.elem_b) >= u64(a_id) ||
			   b_info.elem_b == 0 || u64(b_info.elem_b) >= u64(b_id) ||
			   !operands_equal(data, a_info.elem_b, b_info.elem_b) {return false}
		}
		if a_info.kind == .Map {
			if a_info.elem_a == 0 || u64(a_info.elem_a) >= u64(a_id) ||
			   b_info.elem_a == 0 || u64(b_info.elem_a) >= u64(b_id) ||
			   !operands_equal(data, a_info.elem_a, b_info.elem_a) {return false}
			left, right = a_info.elem_b, b_info.elem_b
		} else {
			left, right = a_info.elem_a, b_info.elem_a
		}
		if left == 0 || u64(left) >= u64(a_id) || right == 0 || u64(right) >= u64(b_id) {return false}
	}
}

@(private="package", require_results)
canonical_id :: proc "contextless" (data: ^Artifact_Data, id: Type_ID) -> (Type_ID, bool) {
	current := id
	for _ in 0..=len(data.types) {
		if current == 0 || u64(current) > u64(len(data.types)) {
			return 0, false
		}
		info := data.types[int(current) - 1]
		if info.kind != .Alias {
			return current, true
		}
		if info.elem_a == 0 || u64(info.elem_a) >= u64(current) {
			return 0, false
		}
		current = info.elem_a
	}
	return 0, false
}

@(private="package", require_results)
validate_types :: proc "contextless" (data: ^Artifact_Data) -> Error {
	if u64(len(data.types)) > u64(max(u32)) {
		return .Too_Large
	}
	for info, i in data.types {
		id := u64(i) + 1
		if info.members != 0 || info.params != 0 || info.results != 0 || info.conv_len != 0 {
			if info.kind != .Struct && info.kind != .Union && info.kind != .Proc && info.kind != .Enum && info.kind != .Bit_Field {
				return .Dangling_Reference
			}
		}
		switch info.kind {
		case .Basic, .Dynamic_Array, .Fixed_Dynamic_Array, .Enumerated_Array, .SOA_Pointer, .Bit_Field, .SIMD, .Tuple:
			return .Invalid_Kind
		case .Boolean:
			if info.elem_a != 0 || info.elem_b != 0 || info.count != 0 {
				return .Dangling_Reference
			}
			if info.bits != 0 && info.bits != 8 && info.bits != 16 && info.bits != 32 && info.bits != 64 {
				return .Invalid_Kind
			}
		case .Void, .String, .Any, .CString, .Typeid, .Raw_Pointer:
			if info.elem_a != 0 || info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Integer:
			if info.elem_a != 0 || info.elem_b != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Float:
			if info.elem_a != 0 || info.elem_b != 0 || info.count != 0 {
				return .Dangling_Reference
			}
			if info.bits != 16 && info.bits != 32 && info.bits != 64 {
				return .Invalid_Kind
			}
		case .Alias, .Pointer, .Multi_Pointer, .Slice:
			if info.elem_a == 0 || u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Distinct:
			if info.elem_a == 0 || u64(info.elem_a) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if u64(info.elem_a) >= id && !is_reserved_named(data, Type_ID(id)) {
				return .Dangling_Reference
			}
			if info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Array:
			if info.elem_a == 0 || u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if info.elem_b != 0 || info.bits != 0 {
				return .Dangling_Reference
			}
		case .Map:
			if info.elem_a == 0 || u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if info.elem_b == 0 || u64(info.elem_b) >= id || u64(info.elem_b) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Matrix:
			if info.retained_matrix {return .Invalid_Kind}
			if info.elem_a == 0 || u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
			if info.members != 0 || info.params != 0 || info.results != 0 || info.conv_len != 0 {
				return .Dangling_Reference
			}
			if info.poly_len != 0 {
				return .Dangling_Reference
			}
		case .Struct, .Union:
			if info.retained_struct || info.retained_union {return .Invalid_Kind}
			if info.members == 0 || u64(info.members) > u64(len(data.scopes)) {
				return .Dangling_Reference
			}
			if info.elem_a != 0 || info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Enum:
			if info.retained_enum {return .Invalid_Kind}
			if info.members == 0 || u64(info.members) > u64(len(data.scopes)) {
				return .Dangling_Reference
			}
			if info.elem_a == 0 || u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
				return .Dangling_Reference
			}
			if data.types[int(info.elem_a) - 1].kind != .Integer {
				return .Invalid_Kind
			}
			if info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Bit_Set:
			if info.retained_bit_set {return .Invalid_Kind}
			if info.elem_a != 0 {
				if u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
					return .Dangling_Reference
				}
				if data.types[int(info.elem_a) - 1].kind != .Enum {
					return .Invalid_Kind
				}
			}
			if info.elem_b != 0 && (u64(info.elem_b) >= id || u64(info.elem_b) > u64(len(data.types))) {
				return .Dangling_Reference
			}
			if info.elem_b == 0 && info.count > 128 {
				return .Too_Small
			}
			if info.bits != 0 || info.members != 0 || info.params != 0 || info.results != 0 || info.conv_len != 0 {
				return .Dangling_Reference
			}
		case .Proc:
			if info.retained_proc {return .Invalid_Kind}
			if info.params == 0 || u64(info.params) > u64(len(data.scopes)) {
				return .Dangling_Reference
			}
			if info.results == 0 || u64(info.results) > u64(len(data.scopes)) {
				return .Dangling_Reference
			}
			if u64(info.conv_off) + u64(info.conv_len) > u64(len(data.pool)) {
				return .Dangling_Reference
			}
			if info.elem_a != 0 || info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Poly:
			if info.poly_len == 0 || u64(info.poly_off) + u64(info.poly_len) > u64(len(data.pool)) {
				return .Dangling_Reference
			}
			if info.elem_a != 0 || info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
			if info.members != 0 || info.params != 0 || info.results != 0 || info.conv_len != 0 {
				return .Dangling_Reference
			}
		case .Invalid:
			return .Invalid_Kind
		}
	}
	return .None
}
