package semantic

import "core:testing"

@(test)
retained_universe_binds_types_values_and_builtins :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	testing.expect_value(t, retained_initialize_universe(checker, pkg), Error.Invalid_Scope)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe), Error.None) {return}
	testing.expect_value(t, retained_initialize_universe(checker, universe), Error.Invalid_Value)

	byte, byte_error := lookup_name(artifact, file, "byte")
	u8_symbol, u8_error := lookup_name(artifact, file, "u8")
	if !testing.expect_value(t, byte_error, Error.None) || !testing.expect_value(t, u8_error, Error.None) {return}
	byte_value, byte_value_error := retained_universe_operand(checker, byte)
	u8_value, u8_value_error := retained_universe_operand(checker, u8_symbol)
	testing.expect_value(t, byte_value_error, Error.None)
	testing.expect_value(t, u8_value_error, Error.None)
	testing.expect_value(t, byte_value.mode, Addressing_Mode.Type)
	equal, equal_error := types_equal(artifact, byte_value.type, u8_value.type)
	testing.expect_value(t, equal_error, Error.None)
	testing.expect(t, equal)
	for expected in ([2]bool{true, false}) {
		name := "true" if expected else "false"
		symbol, lookup_error := lookup_name(artifact, file, name)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		value, value_error := retained_universe_operand(checker, symbol)
		testing.expect_value(t, value_error, Error.None)
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		basic, basic_error := retained_basic_info(artifact, value.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
		if !testing.expect(t, value.exact != 0) {return}
		exact := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value
		testing.expect_value(t, exact.kind, Exact_Kind.Bool)
		testing.expect_value(t, exact.boolean, expected)
	}
	nil_symbol, nil_error := lookup_name(artifact, file, "nil")
	testing.expect_value(t, nil_error, Error.None)
	nil_value, nil_value_error := retained_universe_operand(checker, nil_symbol)
	testing.expect_value(t, nil_value_error, Error.None)
	testing.expect_value(t, nil_value.mode, Addressing_Mode.Value)
	nil_basic, nil_basic_error := retained_basic_info(artifact, nil_value.type)
	testing.expect_value(t, nil_basic_error, Error.None)
	testing.expect_value(t, nil_basic.untyped, Retained_Untyped_Kind.Nil)

	first, _ := lookup_name(artifact, file, "expand_values")
	alias, _ := lookup_name(artifact, file, "expand_to_tuple")
	first_value, _ := retained_universe_operand(checker, first)
	alias_value, _ := retained_universe_operand(checker, alias)
	testing.expect(t, first != alias)
	testing.expect_value(t, first_value.mode, Addressing_Mode.Builtin)
	testing.expect_value(t, first_value.builtin, Builtin_ID(Builtin_Kind.Expand_Values))
	testing.expect_value(t, alias_value.builtin, first_value.builtin)
	local, local_error := artifact_symbol(artifact, "len", file, .Variable, 0, false, {})
	testing.expect_value(t, local_error, Error.None)
	found, found_error := lookup_name(artifact, file, "len")
	testing.expect_value(t, found_error, Error.None)
	testing.expect_value(t, found, local)
	_, non_universe_error := retained_universe_operand(checker, found)
	testing.expect_value(t, non_universe_error, Error.Unresolved)
	_, invalid_error := retained_universe_operand(checker, 0)
	testing.expect_value(t, invalid_error, Error.Invalid_Symbol)
}
