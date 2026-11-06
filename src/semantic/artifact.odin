package semantic

import "../source"
import "../target"
import "core:mem"

// One checked package owns one artifact: allocator-owned tables with
// artifact-scoped IDs. Zero is invalid for every ID and IDs never cross
// artifacts. Names copy into an artifact text pool and symbols keep
// offsets, so stored names survive pool growth; materialized name views
// borrow the pool and stay valid until the next append or destroy. No
// parser scratch or mutable syntax storage is retained. References must
// already exist when recorded, apart from the base of a reserved named type.
// Publication validates named inline-type cycles. Enum values, bit-set ranges, and
// aggregate policies live in their own ordered tables keyed by owner;
// publishing re-checks their references, kinds, and one-row-per-owner
// shape. Allocation failure fails one append
// closed and leaves the recorded prefix valid. Publishing seals the
// artifact and re-checks every invariant; only published artifacts enter
// lowering. Scopes precede their members; types and symbols can be recorded
// before inferred details are available.

Artifact :: distinct rawptr

Scope :: struct {
	parent: Scope_ID,
	kind:   Scope_Kind,
}

Symbol :: struct {
	name_off: u32,
	name_len: u32,
	scope:    Scope_ID,
	kind:     Symbol_Kind,
	type:     Type_ID,
	private:  bool,
	span:     source.Span,
	// True when the name is a transparent alias formed from a
	// type-name reference rather than a nominal definition. The
	// driver sets it at alias formation from syntax roles;
	// renderers prefer definitions while keeping first-match
	// behavior when every candidate is an alias.
	alias:    bool,
	no_alias: bool,
	by_ptr:   bool,
	no_capture: bool,
	any_int: bool,
	soa_metadata: bool,
	static_storage: bool,
	readonly_storage: bool,
}

Type_Info :: struct {
	kind:     Type_Kind,
	elem_a:   Type_ID,
	elem_b:   Type_ID,
	bits:     u16,
	signed:   bool,
	count:    u64,
	// Matrix dimensions and layout order for `.Matrix`.
	rows:     u64,
	cols:     u64,
	matrix_row_major: bool,
	members:  Scope_ID,
	params:   Scope_ID,
	results:  Scope_ID,
	conv_off: u32,
	conv_len: u32,
	// Pooled `$` name for Poly variables; zero for every other kind.
	poly_off: u32,
	poly_len: u32,
	typeid_name_off: u32,
	typeid_name_len: u32,
	basic: Retained_Basic,
	retained_struct: bool,
	retained_aggregate_invalid: bool,
	retained_struct_packed: bool,
	retained_struct_raw_union: bool,
	retained_struct_all_or_none: bool,
	retained_struct_simple: bool,
	retained_struct_align: u64,
	retained_struct_natural_align: u64,
	retained_soa: bool,
	retained_soa_slice: bool,
	retained_soa_dynamic: bool,
	retained_enum_array_sparse: bool,
	retained_bit_set_range: bool,
	retained_bit_set_lower, retained_bit_set_upper: i64,
	retained_union: bool,
	retained_union_nil: Nil_Policy,
	retained_union_invalid_nil: bool,
	retained_union_align: u64,
	retained_union_natural_align: u64,
	retained_proc: bool,
	retained_proc_variadic: bool,
	retained_proc_c_vararg: bool,
	retained_proc_diverging: bool,
	retained_proc_optional: bool,
	retained_proc_invalid: bool,
	retained_proc_variadic_index: u32,
	retained_enum: bool,
	retained_bit_set: bool,
	retained_matrix: bool,
	retained_invalid_map_key: bool,
	enum_complete: bool,
	enum_base_size: u16,
	enum_next_index: u32,
	enum_min_index: u32,
	enum_max_index: u32,
	enum_min: Constant_ID,
	enum_max: Constant_ID,
	enum_last: Constant_ID,
}

Constant :: struct {
	type:        Type_ID,
	kind:        Constant_Kind,
	text_off:    u32,
	text_len:    u32,
	float_width: u16,
	payload:     u64,
}

Checked :: struct {
	expression: Expression,
	status:     Check_Status,
}

@(private="package")
Artifact_Data :: struct {
	allocator: mem.Allocator,
	retained_layout: target.Layout,
	retained_layout_bound: bool,
	scopes:    [dynamic]Scope,
	symbols:   [dynamic]Symbol,
	scope_last_symbol: [dynamic]Symbol_ID,
	previous_symbol: [dynamic]Symbol_ID,
	scope_names: [dynamic]Scope_Name_Slot,
	scope_name_count: int,
	types:     [dynamic]Type_Info,
	named_types: [dynamic]Type_ID,
	constants:   [dynamic]Constant,
	array_constants: [dynamic]Array_Constant_Record,
	array_elements: [dynamic]Array_Constant_Element,
	checked:     [dynamic]Checked,
	obligations: [dynamic]Obligation,
	usings:      [dynamic]Using_Edge,
	enum_values: [dynamic]Enum_Value,
	bit_ranges:  [dynamic]Bit_Set_Range,
	bit_fields:  [dynamic]Retained_Bit_Field_Entry,
	tuples: [dynamic]Retained_Tuple,
	tuple_elements: [dynamic]Retained_Tuple_Element,
	field_tags:  [dynamic]Retained_Field_Tag,
	policies:    [dynamic]Aggregate_Policy,
	defaults:    [dynamic]Symbol_Default,
	group_members: [dynamic]Proc_Group_Member,
	proc_signatures: [dynamic]Proc_Signature_Text,
	constant_returns: [dynamic]Constant_Return,
	call_returns: [dynamic]Call_Return,
	empty_procedures: [dynamic]Empty_Procedure,
	retention_roots: [dynamic]Retention_Root,
	retention_dependencies: [dynamic]Retention_Dependency,
	pointer_subtypes: [dynamic]Retained_Pointer_Subtype,
	proc_target_features: [dynamic]Retained_Proc_Target_Features,
	retained_procedures: [dynamic]Retained_Procedure_Info,
	generic_instances: [dynamic]Retained_Generic_Instance,
	generic_arguments: [dynamic]Retained_Generic_Argument,
	pool:        [dynamic]u8,
	published:   bool,
}

@(require_results)
create_artifact :: proc(allocator: mem.Allocator) -> (Artifact, Error) {
	if allocator.procedure == nil {
		return nil, .Invalid_Allocator
	}
	data, data_error := new(Artifact_Data, allocator)
	if data_error != nil || data == nil {
		return nil, .Allocation_Failed
	}
	data.allocator = allocator
	artifact := Artifact(data)
	succeeded := false
	defer if !succeeded {
		destroy_artifact(&artifact)
	}
	scopes, scopes_error := make([dynamic]Scope, 0, 8, allocator)
	symbols, symbols_error := make([dynamic]Symbol, 0, 8, allocator)
	scope_last_symbol, scope_index_error := make([dynamic]Symbol_ID, 0, 8, allocator)
	previous_symbol, symbol_index_error := make([dynamic]Symbol_ID, 0, 8, allocator)
	types, types_error := make([dynamic]Type_Info, 0, 8, allocator)
	named_types, named_types_error := make([dynamic]Type_ID, 0, 8, allocator)
	constants, constants_error := make([dynamic]Constant, 0, 8, allocator)
	checked, checked_error := make([dynamic]Checked, 0, 8, allocator)
	obligations, obligations_error := make([dynamic]Obligation, 0, 8, allocator)
	usings, usings_error := make([dynamic]Using_Edge, 0, 4, allocator)
	enum_values, enum_values_error := make([dynamic]Enum_Value, 0, 8, allocator)
	bit_ranges, bit_ranges_error := make([dynamic]Bit_Set_Range, 0, 4, allocator)
	bit_fields, bit_fields_error := make([dynamic]Retained_Bit_Field_Entry, 0, 4, allocator)
	tuples, tuples_error := make([dynamic]Retained_Tuple, 0, 4, allocator)
	tuple_elements, tuple_elements_error := make([dynamic]Retained_Tuple_Element, 0, 4, allocator)
	field_tags, field_tags_error := make([dynamic]Retained_Field_Tag, 0, 4, allocator)
	policies, policies_error := make([dynamic]Aggregate_Policy, 0, 4, allocator)
	defaults, defaults_error := make([dynamic]Symbol_Default, 0, 4, allocator)
	group_members, group_members_error := make([dynamic]Proc_Group_Member, 0, 4, allocator)
	pool, pool_error := make([dynamic]u8, 0, 64, allocator)
	data.scopes = scopes
	data.symbols = symbols
	data.scope_last_symbol = scope_last_symbol
	data.previous_symbol = previous_symbol
	data.types = types
	data.named_types = named_types
	data.constants = constants
	data.checked = checked
	data.obligations = obligations
	data.usings = usings
	data.enum_values = enum_values
	data.bit_ranges = bit_ranges
	data.bit_fields = bit_fields
	data.tuple_elements = tuple_elements
	data.tuples = tuples
	data.field_tags = field_tags
	data.policies = policies
	data.defaults = defaults
	data.group_members = group_members
	data.pool = pool
	if scopes_error != nil || symbols_error != nil || scope_index_error != nil || symbol_index_error != nil || types_error != nil || named_types_error != nil || constants_error != nil || checked_error != nil || obligations_error != nil || usings_error != nil || enum_values_error != nil || bit_ranges_error != nil || bit_fields_error != nil || tuples_error != nil || tuple_elements_error != nil || field_tags_error != nil || policies_error != nil || defaults_error != nil || group_members_error != nil || pool_error != nil {
		return nil, .Allocation_Failed
	}
	array_constants, array_constants_error := make([dynamic]Array_Constant_Record, 0, 4, allocator)
	if array_constants_error != nil { return nil, .Allocation_Failed }
	data.array_constants = array_constants
	array_elements, array_elements_error := make([dynamic]Array_Constant_Element, 0, 8, allocator)
	if array_elements_error != nil { return nil, .Allocation_Failed }
	data.array_elements = array_elements
	proc_signatures, signatures_error := make([dynamic]Proc_Signature_Text, 0, 4, allocator)
	data.proc_signatures = proc_signatures
	if signatures_error != nil || cap(proc_signatures) < 4 { return nil, .Allocation_Failed }
	succeeded = true
	return artifact, .None
}

destroy_artifact :: proc(artifact: ^Artifact) {
	if artifact == nil || artifact^ == nil {
		return
	}
	data := (^Artifact_Data)(artifact^)
	allocator := data.allocator
	delete(data.scopes)
	delete(data.symbols)
	delete(data.scope_last_symbol)
	delete(data.previous_symbol)
	delete(data.scope_names)
	delete(data.types)
	delete(data.named_types)
	delete(data.constants)
	delete(data.array_constants)
	delete(data.array_elements)
	delete(data.checked)
	delete(data.obligations)
	delete(data.usings)
	delete(data.enum_values)
	delete(data.bit_ranges)
	delete(data.bit_fields)
	delete(data.tuple_elements)
	delete(data.tuples)
	delete(data.field_tags)
	delete(data.policies)
	delete(data.defaults)
	delete(data.group_members)
	delete(data.proc_signatures)
	delete(data.constant_returns)
	delete(data.call_returns)
	delete(data.empty_procedures)
	delete(data.retention_roots)
	delete(data.retention_dependencies)
	delete(data.pointer_subtypes)
	delete(data.proc_target_features)
	delete(data.retained_procedures)
	delete(data.generic_instances)
	delete(data.generic_arguments)
	delete(data.pool)
	free(data, allocator)
	artifact^ = nil
}

// Seals the artifact after re-checking its invariants. Idempotent: a sealed
// artifact publishes again cleanly.
@(require_results)
publish_artifact :: proc(artifact: Artifact) -> Error {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return data_error
	}
	if data.published {
		return .None
	}
	if error := validate_artifact(data); error != .None {
		return error
	}
	if error := validate_named_inline_cycles(data); error != .None {
		return error
	}
	if error := validate_constant_returns(data); error != .None {
		return error
	}
	if error := validate_call_returns(data); error != .None {
		return error
	}
	if error := validate_empty_procedures(data); error != .None {
		return error
	}
	if error := validate_retained_procedures(data); error != .None {
		return error
	}
	if error := validate_retention(data); error != .None {
		return error
	}
	if error := retained_generic_validate_instances(data); error != .None {
		return error
	}
	data.published = true
	return .None
}

@(require_results)
artifact_scope :: proc(artifact: Artifact, parent: Scope_ID, kind: Scope_Kind) -> (Scope_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if kind <= .Invalid || kind > .File {
		return 0, .Invalid_Kind
	}
	if parent != 0 && u64(parent) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	if u64(len(data.scopes)) >= u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.scopes, len(data.scopes) + 1) != nil ||
	   reserve(&data.scope_last_symbol, len(data.scope_last_symbol) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&data.scopes, Scope{parent, kind})
	append(&data.scope_last_symbol, Symbol_ID(0))
	return Scope_ID(len(data.scopes)), .None
}

@(require_results)
artifact_symbol :: proc(artifact: Artifact, name: string, scope: Scope_ID, kind: Symbol_Kind, type: Type_ID, private: bool, span: source.Span) -> (Symbol_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if kind <= .Invalid || kind > .Label {
		return 0, .Invalid_Kind
	}
	if scope == 0 || u64(scope) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	// Type 0 means not yet inferred; checking assigns a type before lowering.
	if type != 0 && u64(type) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	if u64(len(data.symbols)) >= u64(max(u32)) || u64(len(data.pool)) + u64(len(name)) > u64(max(u32)) {
		return 0, .Too_Large
	}
	if index_error := scope_name_prepare(data, scope, name); index_error != .None {
		return 0, index_error
	}
	if reserve(&data.pool, len(data.pool) + len(name)) != nil || reserve(&data.symbols, len(data.symbols) + 1) != nil ||
	   reserve(&data.previous_symbol, len(data.previous_symbol) + 1) != nil {
		return 0, .Allocation_Failed
	}
	off := u32(len(data.pool))
	append(&data.pool, name)
	append(&data.symbols, Symbol{name_off = off, name_len = u32(len(name)), scope = scope, kind = kind, type = type, private = private, span = span})
	artifact_index_last_symbol(data, scope)
	return Symbol_ID(len(data.symbols)), .None
}

@(private="package")
artifact_index_last_symbol :: proc(data: ^Artifact_Data, scope: Scope_ID) {
	append(&data.previous_symbol, data.scope_last_symbol[int(scope) - 1])
	data.scope_last_symbol[int(scope) - 1] = Symbol_ID(len(data.symbols))
	scope_name_insert(data, Symbol_ID(len(data.symbols)))
}

// Records the no-alias policy on one parameter symbol before publication.
@(require_results)
artifact_mark_parameter_no_alias :: proc(artifact: Artifact, symbol: Symbol_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return data_error }
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) { return .Invalid_Symbol }
	entry := &data.symbols[int(symbol) - 1]
	if entry.kind != .Variable { return .Invalid_Kind }
	valid, valid_error := is_no_alias_parameter_type(artifact, entry.type)
	if valid_error != .None || !valid { return .Invalid_Type }
	entry.no_alias = true
	return .None
}

// Records by-pointer passing policy on a non-pointer-like parameter.
@(require_results)
artifact_mark_parameter_by_ptr :: proc(artifact: Artifact, symbol: Symbol_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return data_error }
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) { return .Invalid_Symbol }
	entry := &data.symbols[int(symbol) - 1]
	if entry.kind != .Variable { return .Invalid_Kind }
	pointer_like, type_error := is_no_alias_parameter_type(artifact, entry.type)
	if type_error != .None || pointer_like { return .Invalid_Type }
	entry.by_ptr = true
	return .None
}

// Records a deferred no-capture policy on a polymorphic parameter.
@(require_results)
artifact_mark_parameter_no_capture :: proc(artifact: Artifact, symbol: Symbol_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return data_error }
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) { return .Invalid_Symbol }
	entry := &data.symbols[int(symbol) - 1]
	if entry.kind != .Variable { return .Invalid_Kind }
	if entry.type == 0 || !pattern_has_poly_var(artifact, entry.type, 0) { return .Invalid_Type }
	entry.no_capture = true
	return .None
}

// Records integer-compatible argument policy on one validated parameter.
@(require_results)
artifact_mark_parameter_any_int :: proc(artifact: Artifact, symbol: Symbol_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None { return data_error }
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) { return .Invalid_Symbol }
	entry := &data.symbols[int(symbol) - 1]
	if entry.kind != .Variable { return .Invalid_Kind }
	valid, valid_error := is_any_int_parameter_type(artifact, entry.type)
	if valid_error != .None || !valid { return .Invalid_Type }
	entry.any_int = true
	return .None
}

// Assigns a symbol's type after checking inferred it. Both the symbol
// and the type must already exist; the artifact must still be writable.
// Declaration drivers record names before values so forward references
// resolve, then assign each inferred type once its value checks.
@(require_results)
artifact_assign_symbol_type :: proc(artifact: Artifact, symbol: Symbol_ID, type: Type_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return data_error
	}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	if type == 0 || u64(type) > u64(len(data.types)) {
		return .Invalid_Type
	}
	if data.symbols[int(symbol) - 1].any_int {
		valid, valid_error := is_any_int_parameter_type(artifact, type)
		if valid_error != .None || !valid { return .Invalid_Type }
	}
	if data.symbols[int(symbol) - 1].no_capture && !pattern_has_poly_var(artifact, type, 0) { return .Invalid_Type }
	if data.symbols[int(symbol) - 1].by_ptr {
		pointer_like, type_error := is_no_alias_parameter_type(artifact, type)
		if type_error != .None || pointer_like { return .Invalid_Type }
	}
	if data.symbols[int(symbol) - 1].no_alias {
		valid, valid_error := is_no_alias_parameter_type(artifact, type)
		if valid_error != .None || !valid { return .Invalid_Type }
	}
	for default in data.defaults {
		if default.symbol == symbol && default.is_nil && !goal_is_nilable(artifact, type) { return .Invalid_Type }
	}
	data.symbols[int(symbol) - 1].type = type
	return .None
}

// Reassigns a symbol's kind, so a driver can promote a constant
// whose value resolves as a type into a type name. The symbol must
// already exist and the kind must be valid; the artifact must still
// be writable.
@(require_results)
artifact_assign_symbol_kind :: proc(artifact: Artifact, symbol: Symbol_ID, kind: Symbol_Kind) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return data_error
	}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	if kind <= .Invalid || kind > .Label {
		return .Invalid_Kind
	}
	if kind != .Variable {
		if data.symbols[int(symbol) - 1].no_alias || data.symbols[int(symbol) - 1].by_ptr || data.symbols[int(symbol) - 1].no_capture || data.symbols[int(symbol) - 1].any_int { return .Invalid_Kind }
		for default in data.defaults {
			if default.symbol == symbol && default.is_nil { return .Invalid_Kind }
		}
	}
	data.symbols[int(symbol) - 1].kind = kind
	return .None
}

// Marks a symbol as a transparent alias, so renderers prefer the
// nominal definition while keeping first-match behavior when every
// candidate is an alias. The symbol must already exist; the artifact
// must still be writable.
@(require_results)
artifact_mark_symbol_alias :: proc(artifact: Artifact, symbol: Symbol_ID) -> Error {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return data_error
	}
	if symbol == 0 || u64(symbol) > u64(len(data.symbols)) {
		return .Invalid_Symbol
	}
	data.symbols[int(symbol) - 1].alias = true
	return .None
}

@(require_results)
artifact_type :: proc(artifact: Artifact, kind: Type_Kind) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if kind != .Void && kind != .Boolean && kind != .String && kind != .Any && kind != .CString && kind != .Raw_Pointer && kind != .Typeid {
		return 0, .Invalid_Kind
	}
	return append_type(data, Type_Info{kind = kind})
}

// Creates a sized boolean; widths are measured in bits.
@(require_results)
artifact_boolean :: proc(artifact: Artifact, bits: u16) -> (Type_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if bits != 8 && bits != 16 && bits != 32 && bits != 64 {
		return 0, .Invalid_Kind
	}
	return append_type(data, Type_Info{kind = .Boolean, bits = bits})
}

@(private="package", require_results)
retained_reserve :: proc(array: ^[dynamic]$T, required: int) -> bool {
	if required <= cap(array^) {return true}
	capacity := cap(array^)
	if capacity < 8 {
		capacity = 8
	} else if capacity <= max(int) / 2 {
		capacity *= 2
	} else {
		capacity = required
	}
	capacity = max(capacity, required)
	if reserve(array, capacity) == nil {return true}
	return capacity != required && reserve(array, required) == nil
}

@(private="package", require_results)
append_type :: proc(data: ^Artifact_Data, info: Type_Info) -> (Type_ID, Error) {
	if u64(len(data.types)) >= u64(max(u32)) {
		return 0, .Too_Large
	}
	if !retained_reserve(&data.types, len(data.types) + 1) {
		return 0, .Allocation_Failed
	}
	append(&data.types, info)
	return Type_ID(len(data.types)), .None
}

// Records an integer or rational constant from canonical text. Canonical
// integers are `-?[0-9]+` without leading zeros (`-0` is not canonical);
// canonical rationals are `num/den` of two canonical integers with a
// positive denominator other than 0 or 1. Type 0 means unconstrained; the
// checker assigns a type before lowering. Canonicality of values (such as
// reduced fractions) is the producer's contract; see constant.odin.
@(require_results)
artifact_constant_integer :: proc(artifact: Artifact, type: Type_ID, text: string) -> (Constant_ID, Error) {
	return artifact_constant_text(artifact, type, .Integer, text)
}

@(require_results)
artifact_constant_rational :: proc(artifact: Artifact, type: Type_ID, text: string) -> (Constant_ID, Error) {
	return artifact_constant_text(artifact, type, .Rational, text)
}

@(private="package", require_results)
artifact_constant_text :: proc(artifact: Artifact, type: Type_ID, kind: Constant_Kind, text: string) -> (Constant_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if type != 0 && u64(type) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	if !valid_constant_text(kind, text) {
		return 0, .Invalid_Value
	}
	if u64(len(data.constants)) >= u64(max(u32)) || u64(len(data.pool)) + u64(len(text)) > u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.pool, len(data.pool) + len(text)) != nil || reserve(&data.constants, len(data.constants) + 1) != nil {
		return 0, .Allocation_Failed
	}
	off := u32(len(data.pool))
	append(&data.pool, text)
	append(&data.constants, Constant{type = type, kind = kind, text_off = off, text_len = u32(len(text))})
	return Constant_ID(len(data.constants)), .None
}

// Records a boolean constant from its canonical text, "true" or "false".
// Type 0 means unconstrained; the checker assigns a type before lowering.
@(require_results)
artifact_constant_boolean :: proc(artifact: Artifact, type: Type_ID, text: string) -> (Constant_ID, Error) {
	if text != "true" && text != "false" {
		return 0, .Invalid_Value
	}
	return artifact_constant_text(artifact, type, .Boolean, text)
}

// Records a string constant from its raw bytes. Any bytes are valid,
// including the empty string; the pool bound caps the length. Type 0
// means unconstrained; the checker assigns a type before lowering.
@(require_results)
artifact_constant_string :: proc(artifact: Artifact, type: Type_ID, text: string) -> (Constant_ID, Error) {
	return artifact_constant_text(artifact, type, .String, text)
}

// Records a floating-point bit pattern with its width. Widths are 16, 32,
// or 64 from 4, 8, or 16 hexadecimal digits; the type is always explicit,
// never unconstrained.
@(require_results)
artifact_constant_bits :: proc(artifact: Artifact, type: Type_ID, width: u16, payload: u64) -> (Constant_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if width != 16 && width != 32 && width != 64 {
		return 0, .Invalid_Kind
	}
	if type == 0 || u64(type) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	if u64(len(data.constants)) >= u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.constants, len(data.constants) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&data.constants, Constant{type = type, kind = .Float_Bits, float_width = width, payload = payload})
	return Constant_ID(len(data.constants)), .None
}

@(private="package", require_results)
valid_constant_text :: proc(kind: Constant_Kind, text: string) -> bool {
	if kind == .Boolean {
		return text == "true" || text == "false"
	}
	if kind == .String {
		return true
	}
	if kind == .Integer {
		return valid_canonical_int(text)
	}
	if kind == .Rational {
		slash := -1
		for i in 0..<len(text) {
			if text[i] == '/' {
				if slash >= 0 {
					return false
				}
				slash = i
			}
		}
		if slash <= 0 || slash == len(text) - 1 {
			return false
		}
		num := text[:slash]
		den := text[slash + 1:]
		if !valid_canonical_int(num) || !valid_canonical_int(den) {
			return false
		}
		if den == "0" || den[0] == '-' {
			return false
		}
		// Whole-valued decimal literals record with a unit denominator
		// (`3.0` arrives as `3/1`) so their float domain survives; zero
		// takes the same shape (`0/1`) while every other zero numerator
		// stays invalid.
		if num == "0" && den != "1" {
			return false
		}
		return true
	}
	return false
}

@(private="package", require_results)
valid_canonical_int :: proc(text: string) -> bool {
	if len(text) == 0 {
		return false
	}
	digits := text
	if digits[0] == '-' {
		if len(digits) == 1 {
			return false
		}
		digits = digits[1:]
	}
	for i in 0..<len(digits) {
		if digits[i] < '0' || digits[i] > '9' {
			return false
		}
	}
	if len(digits) > 1 && digits[0] == '0' {
		return false
	}
	if text == "-0" {
		return false
	}
	return true
}

@(require_results)
artifact_checked :: proc(artifact: Artifact, expression: Expression, status: Check_Status) -> (Checked_ID, Error) {
	data, data_error := artifact_writable(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if status > .Has_Errors {
		return 0, .Invalid_Kind
	}
	if expression.type == 0 || u64(expression.type) > u64(len(data.types)) {
		return 0, .Invalid_Type
	}
	if u64(len(data.checked)) >= u64(max(u32)) {
		return 0, .Too_Large
	}
	if reserve(&data.checked, len(data.checked) + 1) != nil {
		return 0, .Allocation_Failed
	}
	append(&data.checked, Checked{expression, status})
	return Checked_ID(len(data.checked)), .None
}

@(require_results)
scope_info :: proc "contextless" (artifact: Artifact, id: Scope_ID) -> (Scope, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	if id == 0 || u64(id) > u64(len(data.scopes)) {
		return {}, .Invalid_Scope
	}
	return data.scopes[int(id) - 1], .None
}

// Answers the parent of a scope, or zero for a root scope with no
// parent. Unknown scopes fail with Invalid_Scope and answer zero,
// so declaration checkers can walk the scope chain on Handles.
@(require_results)
scope_parent :: proc "contextless" (artifact: Artifact, id: Scope_ID) -> (Scope_ID, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if id == 0 || u64(id) > u64(len(data.scopes)) {
		return 0, .Invalid_Scope
	}
	return data.scopes[int(id) - 1].parent, .None
}

@(require_results)
symbol_info :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (Symbol, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return {}, .Invalid_Symbol
	}
	return data.symbols[int(id) - 1], .None
}

// Materializes the symbol's name from the text pool. The view borrows the
// pool and stays valid until the next append or destroy.
@(require_results)
symbol_name :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (string, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", data_error
	}
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return "", .Invalid_Symbol
	}
	symbol := data.symbols[int(id) - 1]
	if u64(symbol.name_off) + u64(symbol.name_len) > u64(len(data.pool)) {
		return "", .Dangling_Reference
	}
	return string(data.pool[symbol.name_off:symbol.name_off + symbol.name_len]), .None
}

// Answers the type recorded for a symbol. Type 0 means not yet
// inferred; checking assigns a type before lowering.
@(require_results)
symbol_type :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (Type_ID, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return 0, .Invalid_Symbol
	}
	return data.symbols[int(id) - 1].type, .None
}

// Answers the scope that owns a symbol. Scope 0 with an Invalid_Symbol
// error means the id names no recorded symbol.
@(require_results)
symbol_scope :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (Scope_ID, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return 0, data_error
	}
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return 0, .Invalid_Symbol
	}
	return data.symbols[int(id) - 1].scope, .None
}

// Answers the kind recorded for a symbol.
@(require_results)
symbol_kind :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (Symbol_Kind, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return .Invalid, data_error
	}
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return .Invalid, .Invalid_Symbol
	}
	return data.symbols[int(id) - 1].kind, .None
}

// Answers the source span recorded for a symbol.
@(require_results)
symbol_span :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (source.Span, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {return {}, data_error}
	if id == 0 || u64(id) > u64(len(data.symbols)) {return {}, .Invalid_Symbol}
	return data.symbols[int(id) - 1].span, .None
}

// Answers whether a symbol is a transparent alias formed from a
// type-name reference rather than a nominal definition.
@(require_results)
symbol_alias :: proc "contextless" (artifact: Artifact, id: Symbol_ID) -> (bool, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return false, data_error
	}
	if id == 0 || u64(id) > u64(len(data.symbols)) {
		return false, .Invalid_Symbol
	}
	return data.symbols[int(id) - 1].alias, .None
}

// Materializes an integer or rational constant's canonical text from the
// pool. The view borrows the pool and stays valid until the next append
// or destroy.
@(require_results)
constant_text :: proc "contextless" (artifact: Artifact, id: Constant_ID) -> (string, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return "", data_error
	}
	if id == 0 || u64(id) > u64(len(data.constants)) {
		return "", .Invalid_Constant
	}
	constant := data.constants[int(id) - 1]
	if constant.kind != .Integer && constant.kind != .Rational && constant.kind != .Boolean && constant.kind != .String {
		return "", .Invalid_Kind
	}
	if u64(constant.text_off) + u64(constant.text_len) > u64(len(data.pool)) {
		return "", .Dangling_Reference
	}
	return string(data.pool[constant.text_off:constant.text_off + constant.text_len]), .None
}

@(require_results)
type_info :: proc "contextless" (artifact: Artifact, id: Type_ID) -> (Type_Info, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	if id == 0 || u64(id) > u64(len(data.types)) {
		return {}, .Invalid_Type
	}
	return data.types[int(id) - 1], .None
}

@(require_results)
constant_info :: proc "contextless" (artifact: Artifact, id: Constant_ID) -> (Constant, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	if id == 0 || u64(id) > u64(len(data.constants)) {
		return {}, .Invalid_Constant
	}
	return data.constants[int(id) - 1], .None
}

@(require_results)
checked_info :: proc "contextless" (artifact: Artifact, id: Checked_ID) -> (Checked, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return {}, data_error
	}
	if id == 0 || u64(id) > u64(len(data.checked)) {
		return {}, .Invalid_Checked
	}
	return data.checked[int(id) - 1], .None
}

@(private="package", require_results)
artifact_data :: proc "contextless" (artifact: Artifact) -> (^Artifact_Data, Error) {
	if artifact == nil {
		return nil, .Invalid_Artifact
	}
	return (^Artifact_Data)(artifact), .None
}

@(private="package", require_results)
artifact_writable :: proc "contextless" (artifact: Artifact) -> (^Artifact_Data, Error) {
	data, data_error := artifact_data(artifact)
	if data_error != .None {
		return nil, data_error
	}
	if data.published {
		return nil, .Published
	}
	return data, .None
}

@(private="package", require_results)
validate_artifact :: proc "contextless" (data: ^Artifact_Data) -> Error {
	if u64(len(data.scopes)) > u64(max(u32)) ||
	   u64(len(data.symbols)) > u64(max(u32)) ||
	   u64(len(data.types)) > u64(max(u32)) ||
	   u64(len(data.named_types)) > u64(max(u32)) ||
	   u64(len(data.constants)) > u64(max(u32)) ||
	   u64(len(data.checked)) > u64(max(u32)) ||
	   u64(len(data.enum_values)) > u64(max(u32)) ||
	   u64(len(data.bit_ranges)) > u64(max(u32)) ||
	   u64(len(data.policies)) > u64(max(u32)) ||
	   u64(len(data.defaults)) > u64(max(u32)) ||
	   u64(len(data.group_members)) > u64(max(u32)) ||
	   u64(len(data.proc_signatures)) > u64(max(u32)) ||
	   u64(len(data.constant_returns)) > u64(max(u32)) ||
	   u64(len(data.pool)) > u64(max(u32)) {
		return .Too_Large
	}
	for scope, i in data.scopes {
		id := u64(i) + 1
		if scope.kind <= .Invalid || scope.kind > .File {
			return .Invalid_Kind
		}
		if scope.parent != 0 && (u64(scope.parent) >= id || u64(scope.parent) > u64(len(data.scopes))) {
			return .Dangling_Reference
		}
	}
	for symbol in data.symbols {
		if symbol.kind <= .Invalid || symbol.kind > .Label {
			return .Invalid_Kind
		}
		if (symbol.static_storage || symbol.readonly_storage) && symbol.kind != .Variable ||
		   symbol.readonly_storage && !symbol.static_storage {
			return .Invalid_Value
		}
		if symbol.scope == 0 || u64(symbol.scope) > u64(len(data.scopes)) {
			return .Dangling_Reference
		}
		// Type 0 means not yet inferred; see artifact_symbol.
		if symbol.type != 0 && u64(symbol.type) > u64(len(data.types)) {
			return .Dangling_Reference
		}
		if u64(symbol.name_off) + u64(symbol.name_len) > u64(len(data.pool)) {
			return .Dangling_Reference
		}
	}
	for entry, i in data.proc_signatures {
		if entry.procedure == 0 || u64(entry.procedure) > u64(len(data.types)) { return .Dangling_Reference }
		if data.types[int(entry.procedure) - 1].kind != .Proc { return .Invalid_Kind }
		if entry.text_len == 0 || u64(entry.text_off) + u64(entry.text_len) > u64(len(data.pool)) { return .Dangling_Reference }
		for prior in data.proc_signatures[:i] { if prior.procedure == entry.procedure { return .Invalid_Value } }
	}
	if error := validate_types(data); error != .None {
		return error
	}
	if error := validate_aggregates(data); error != .None {
		return error
	}
	for constant in data.constants {
		if constant.kind < .Empty || constant.kind > .Nil {
			return .Invalid_Kind
		}
		switch constant.kind {
		case .Empty:
			if constant.text_len != 0 {
				return .Dangling_Reference
			}
		case .Integer, .Rational, .Boolean, .String:
			if u64(constant.text_off) + u64(constant.text_len) > u64(len(data.pool)) {
				return .Dangling_Reference
			}
		case .Array:
			if constant.type == 0 { return .Dangling_Reference }
		case .Nil:
			if constant.type == 0 { return .Dangling_Reference }
			_, permitted, nil_error := composite_nil_kind(Artifact(data), constant.type)
			if nil_error != .None { return .Dangling_Reference }
			if !permitted {
				canonical, id_error := type_identity(Artifact(data), constant.type)
				if id_error != .None || data.types[int(canonical)-1].kind != .Raw_Pointer { return .Dangling_Reference }
			}
		case .Float_Bits:
			if constant.float_width != 16 && constant.float_width != 32 && constant.float_width != 64 {
				return .Invalid_Kind
			}
		}
		if constant.type != 0 && u64(constant.type) > u64(len(data.types)) {
			return .Dangling_Reference
		}
	}
	if error := validate_array_constants(data); error != .None { return error }
	for checked in data.checked {
		if checked.status > .Has_Errors {
			return .Invalid_Kind
		}
		if checked.expression.type == 0 || u64(checked.expression.type) > u64(len(data.types)) {
			return .Dangling_Reference
		}
	}
	if error := validate_obligations(data); error != .None {
		return error
	}
	return validate_usings(data)
}
