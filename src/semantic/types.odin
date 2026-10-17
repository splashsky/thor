package semantic

import "../target"

// Semantic type identity and construction for builtins, aliases, distinct
// bindings, and composites. Constructors always mint fresh IDs; nothing is
// interned. Identity has two layers: type_identity resolves transparent
// aliases to a canonical ID (an alias prints and behaves as its
// underlying type, as the reference shows), while types_equal compares
// canonical structure, so two separately built `^int` values are equal but
// two `distinct int` bindings never are. Operands must already exist when
// recorded, so type-ID cycles are impossible by construction and nominal
// recursion lives one level up through type-name symbols, which checking
// resolves. Pointer-sized integers store bits 0 with their signedness;
// integer_width resolves them against an explicit target description and
// never the host. Aggregates and procedure types arrive with member and
// signature storage.

@(require_results)
artifact_integer :: proc(artifact: Artifact, signed: bool, bits: u16) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	return append_type(data, Type_Info{kind = .Integer, bits = bits, signed = signed})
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

// Resolves an integer type to its width in bits against an explicit target
// description. Bits 0 means pointer-sized. A zero pointer width is a
// misconfigured target, never the host.
@(require_results)
integer_width :: proc "contextless" (info: Type_Info, description: target.Description) -> (u16, Error) {
	if info.kind != .Integer {
		return 0, .Invalid_Type
	}
	if info.bits != 0 {
		return info.bits, .None
	}
	if description.pointer_bits == 0 {
		return 0, .Invalid_Kind
	}
	return description.pointer_bits, .None
}

@(private="package", require_results)
equal_infos :: proc "contextless" (data: ^Artifact_Data, a_id, b_id: Type_ID, a, b: Type_Info) -> bool {
	if a.kind != b.kind {
		return false
	}
	switch a.kind {
	case .Void, .Boolean, .String:
		return true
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
	case .Pointer, .Slice:
		return operands_equal(data, a.elem_a, b.elem_a)
	case .Array:
		return a.count == b.count && operands_equal(data, a.elem_a, b.elem_a)
	case .Map:
		return operands_equal(data, a.elem_a, b.elem_a) && operands_equal(data, a.elem_b, b.elem_b)
	case .Struct, .Union, .Proc:
		return false
	case .Enum:
		return false
	case .Bit_Set:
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
	if a == b {
		return true
	}
	if a == 0 || b == 0 || u64(a) > u64(len(data.types)) || u64(b) > u64(len(data.types)) {
		return false
	}
	a_id, a_ok := canonical_id(data, a)
	b_id, b_ok := canonical_id(data, b)
	if !a_ok || !b_ok {
		return false
	}
	if a_id == b_id {
		return true
	}
	return equal_infos(data, a_id, b_id, data.types[int(a_id) - 1], data.types[int(b_id) - 1])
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
			if info.kind != .Struct && info.kind != .Union && info.kind != .Proc && info.kind != .Enum {
				return .Dangling_Reference
			}
		}
		switch info.kind {
		case .Void, .Boolean, .String:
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
		case .Alias, .Distinct, .Pointer, .Slice:
			if info.elem_a == 0 || u64(info.elem_a) >= id || u64(info.elem_a) > u64(len(data.types)) {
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
		case .Struct, .Union:
			if info.members == 0 || u64(info.members) > u64(len(data.scopes)) {
				return .Dangling_Reference
			}
			if info.elem_a != 0 || info.elem_b != 0 || info.bits != 0 || info.count != 0 {
				return .Dangling_Reference
			}
		case .Enum:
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
