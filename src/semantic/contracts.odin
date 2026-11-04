package semantic

import "../source"

Type_ID :: distinct u32
Symbol_ID :: distinct u32
Scope_ID :: distinct u32
Constant_ID :: distinct u32
Checked_ID :: distinct u32
Obligation_ID :: distinct u32

Tuple_Element :: struct {
	type: Type_ID,
	name: string,
}

Procedure_Variadic :: struct {
	variadic: bool,
	c_vararg: bool,
	index: int,
}

Expression :: struct {
	type: Type_ID,
	span: source.Span,
}

Scope_Kind :: enum {
	Invalid,
	Package,
	Procedure,
	Block,
	// A nested procedure body: name lookup past this boundary
	// hides outer variables while constants keep resolving.
	Nested,
	Universe,
	File,
}

Symbol_Kind :: enum {
	Invalid,
	Variable,
	Constant,
	Procedure,
	Procedure_Group,
	Type_Name,
	Import_Name,
	Library_Name,
	Builtin,
	Nil,
	Label,
}

// Default value of one procedure parameter for call checking: the
// declaration checker records the constant, and calls fill missing
// trailing arguments from it. The written default spelling rides
// along as pool text for candidate signatures, which render
// defaults verbatim; an empty spelling renders nothing.
Symbol_Default :: struct {
	symbol:   Symbol_ID,
	value:    Constant_ID,
	text_off: u32,
	text_len: u32,
	is_nil: bool,
}

// One member of a procedure group for overload resolution. Members
// reference procedures or nested groups; declaration checking rejects
// duplicate signatures, so call resolution takes the first exact
// match by score without ambiguity handling.
Proc_Group_Member :: struct {
	group:  Symbol_ID,
	member: Symbol_ID,
}

// Structural type vocabulary. Aggregates and procedure types arrive with
// member and signature storage; this set covers builtins, transparent and
// opaque name bindings, and single- or double-operand composites. Enum
// values persist as Enum_Value rows against the member scope; bit sets
// record their element or range bounds separately from the width-derived
// backing the layout query computes.
Type_Kind :: enum {
	Invalid,
	Void,
	Boolean,
	Integer,
	Float,
	Alias,
	Distinct,
	Pointer,
	// Multi-pointer `[^]T`: dereferencing one is an error (index
	// `mp[0]` instead) while indexing, nilability, and rendering
	// follow the slice/pointer rules at each use site.
	Multi_Pointer,
	SOA_Pointer,
	Slice,
	Array,
	Enumerated_Array,
	Map,
	// `matrix[R, C]T` records explicit dimensions and layout order.
	Matrix,
	Struct,
	Union,
	Enum,
	Bit_Set,
	String,
	// `any` holds any value with its runtime type tag; it is not
	// simply comparable, so comparisons name it in the
	// incomparable shape while arithmetic keeps the mismatch.
	Any,
	// `cstring` is a read-only nil-terminated string pointer:
	// comparisons against untyped string literals conclude
	// cleanly, while `+` with a literal takes the non-constant
	// concatenation shape. It classifies as `.Other`, never as
	// a string side, so concat folding stays string-only.
	CString,
	// Unparameterized pointer with target-defined pointer representation.
	Raw_Pointer,
	// `typeid` names a type identity value: same-spelling
	// equality concludes cleanly, distinct spellings mismatch.
	Typeid,
	Proc,
	Poly,
	Basic,
	Dynamic_Array,
	Fixed_Dynamic_Array,
	Bit_Field,
	SIMD,
	Tuple,
}

// Validated layout policy for one struct or union. Plain is default;
// Packed drops all padding; Raw_Union lays a struct out like a union
// with no tag. Tagged unions carry a tag while No_Nil keeps it without
// a nil value and Shared_Nil additionally shares nil across variants.
Aggregate_Layout :: enum {
	Invalid,
	Plain,
	Packed,
	Raw_Union,
}

Nil_Policy :: enum {
	Invalid,
	Tagged,
	No_Nil,
	Shared_Nil,
}

Constant_Kind :: enum {
	Empty,
	Integer,
	Rational,
	Float_Bits,
	Boolean,
	String,
	Array,
	Nil,
}

Check_Status :: enum {
	Checked,
	Has_Errors,
}

// What circumstances require a check, and therefore when. Ordinary checks
// run when encountered even if unreferenced; generic bodies wait for
// instantiation; selected branches check while inactive branches are only
// recorded; foreign declarations need signature/path checks under body
// rules of their own. Unused declarations are not a separate kind: any
// obligation with referenced=false still requires its check.
Obligation_Kind :: enum {
	Invalid,
	Ordinary,
	Generic,
	Instantiation,
	Selected,
	Inactive,
	Foreign,
}

// Where an obligation comes from. Source_Text is written code;
// Instantiation_Site names the generic through symbol with the call site in
// span; Selection_Branch carries the branch index in detail;
// Import_Edge carries the importing file's symbol; Configuration carries a
// driver-assigned key in detail.
Provenance_Kind :: enum {
	Invalid,
	Source_Text,
	Instantiation_Site,
	Selection_Branch,
	Import_Edge,
	Configuration,
}

Error :: enum {
	None,
	Invalid_Allocator,
	Allocation_Failed,
	Too_Large,
	Invalid_Artifact,
	Published,
	Invalid_Scope,
	Invalid_Symbol,
	Invalid_Type,
	Invalid_Constant,
	Invalid_Checked,
	Invalid_Obligation,
	Invalid_Kind,
	Dangling_Reference,
	Unresolved,
	Exhausted,
	Invalid_Value,
	Division_By_Zero,
	Negative_Shift,
	Overflow,
	Truncates,
	Too_Small,
	Negative_Count,
	Uncovered_Construct,
	Diagnostic_Limit,
}
