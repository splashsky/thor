package semantic

import "core:mem"
import "core:testing"

@(test)
declare_numeric_zero_suggests_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	b32, _ := artifact_boolean(artifact, 32)
	flag_type, _ := artifact_distinct(artifact, boolean)
	alias, _ := artifact_alias(artifact, boolean)
	zero := operator_const(t, artifact, 0, "0")
	float_zero, _ := artifact_constant_rational(artifact, 0, "0/1")
	goals := [?]struct {id: Type_ID, spelling, expected: string}{
		{boolean, "bool", "Cannot convert 'N' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
		{b32, "b32", "Cannot convert 'N' to 'b32' from 'untyped integer', got 0 - Did you want 'false'?"},
		{flag_type, "Flag", "Cannot convert 'N' to 'Flag' from 'untyped integer', got 0 - Did you want 'false'?"},
		{alias, "bool", "Cannot convert 'N' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?"},
	}
	for goal in goals {
		values := [?]Declare_Value{{value = {constant = zero}, spelling = "N", folded = "0"}}
		names := [?]Declare_Name{{name = "x"}}
		types: [1]Type_ID
		diagnostics: declare_case
		found, err := check_declare(artifact, names[:], goal.id, goal.spelling, values[:], false, false, {}, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, goal.expected)}
	}
	values := [?]Declare_Value{{value = {constant = float_zero}, spelling = "0.0", folded = "0"}}
	names := [?]Declare_Name{{name = "x"}}
	types: [1]Type_ID
	diagnostics: declare_case
	found, err := check_declare(artifact, names[:], boolean, "bool", values[:], false, false, {}, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, found, 1)
	if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '0.0' to 'bool' from 'untyped float', got 0 - Did you want 'false'?")}
}

@(test)
assign_numeric_zero_suggests_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	targets := [?]Assign_Target{declare_target("x", boolean, true)}
	values := [?]Declare_Value{declare_value(t, artifact, "0")}
	ops := [?]Assign_Op{.None, .Add, .Bit_And}
	for op in ops {
		diagnostics: declare_case
		found, err := check_assign(artifact, targets[:], values[:], false, op, {}, {}, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, "Cannot convert '0' to 'bool' from 'untyped integer', got 0 - Did you want 'false'?")}
	}
}

@(test)
declare_nonzero_and_typed_zero_do_not_suggest_false :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer := operator_int(t, artifact, true, 0)
	names := [?]Declare_Name{{name = "x"}}
	cases := [?]struct {value: Declare_Value, expected: string}{
		{declare_value(t, artifact, "1"), "Cannot convert '1' to 'bool' from 'untyped integer', got 1"},
		{{value = {type = integer, constant = operator_const(t, artifact, integer, "0")}, spelling = "N", folded = "0"}, "Cannot assign value 'N' of type 'int' to 'bool' in a variable declaration"},
	}
	for item in cases {
		values := [?]Declare_Value{item.value}
		types: [1]Type_ID
		diagnostics: declare_case
		found, err := check_declare(artifact, names[:], boolean, "bool", values[:], false, false, {}, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:], types[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.expected)}
	}
}

@(test)
or_else_conversion_reports_context_and_false_hint :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	boolean := operator_bool(t, artifact)
	integer := operator_int(t, artifact, true, 0)
	false_value, _ := artifact_constant_boolean(artifact, 0, "false")
	cases := [?]struct {value: Declare_Value, expected: string}{
		{{value = {type = boolean}, spelling = "b"}, "Cannot assign value 'b' of type 'bool' to 'int' in or_else"},
		{{value = {constant = false_value}, spelling = "false"}, "Cannot convert untyped value 'false' to 'int' from 'untyped bool' - Did you want '{}'?"},
	}
	for item in cases {
		diagnostics: declare_case
		found, err := check_or_else_value(artifact, integer, "int", item.value, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.expected)}
	}
}

@(test)
or_else_pointer_zero_reports_nil_hint :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	zero := operator_const(t, artifact, 0, "0")
	one := operator_const(t, artifact, 0, "1")
	cases := [?]struct {value: Declare_Value, expected: string}{
		{{value = {constant = zero}, spelling = "0"}, "Cannot convert untyped value '0' to '^int' from 'untyped integer' - Did you want 'nil'?"},
		{{value = {constant = one}, spelling = "1"}, "Cannot convert untyped value '1' to '^int' from 'untyped integer'"},
	}
	for item in cases {
		diagnostics: declare_case
		found, err := check_or_else_value(artifact, pointer, "^int", item.value, declare_description(), context.allocator, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, item.expected)}
	}
}

@(test)
or_else_union_zero_hint_respects_nil_policy :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer := operator_int(t, artifact, true, 0)
	pointer, _ := artifact_pointer(artifact, integer)
	string_type, _ := artifact_type(artifact, .String)
	zero := operator_const(t, artifact, 0, "0")
	buffer: [16384]u8
	arena: mem.Arena
	mem.arena_init(&arena, buffer[:])
	scratch := mem.arena_allocator(&arena)
	policies := [2]bool{false, true}
	for no_nil in policies {
		fields := aggregate_member_scope(t, artifact)
		union_type, _ := artifact_union(artifact, fields)
		diagnostics: declare_case
		variants := [?]Union_Variant{{type = pointer}, {type = string_type}}
		_, variant_error := check_union_variants(artifact, union_type, variants[:], diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, variant_error, Error.None)
		_, policy_error := attach_aggregate_policy(artifact, union_type, {no_nil = no_nil}, {}, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, policy_error, Error.None)
		value := Declare_Value{value = {constant = zero}, spelling = "0"}
		found, err := check_or_else_value(artifact, union_type, "U", value, declare_description(), scratch, diagnostics.messages[:], diagnostics.labels[:], diagnostics.text[:])
		testing.expect_value(t, err, Error.None)
		testing.expect_value(t, found, 1)
		expected := "Cannot convert untyped value '0' to 'U' from 'untyped integer' - Did you want 'nil'?"
		if no_nil {expected = "Cannot convert untyped value '0' to 'U' from 'untyped integer' - Did you want '{}'?"}
		if found == 1 {testing.expect_value(t, diagnostics.messages[0].message, expected)}
	}
}
