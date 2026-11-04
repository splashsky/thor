package semantic

import "core:testing"
import "../source"
import "../target"

// Reference: m3decl_universe_inventory and m3decl_bedrock_universe.
@(test)
retained_reference_universe_names_preserve_full_inventory :: proc(t: ^testing.T) {
	short := [?]string{"untouched"}
	_, unknown_error := retained_reference_universe_names({}, short[:])
	testing.expect_value(t, unknown_error, Error.Uncovered_Construct)
	count, short_error := retained_reference_universe_names({bedrock_known = true}, short[:])
	testing.expect_value(t, short_error, Error.Too_Small)
	testing.expect_value(t, short[0], "untouched")
	names := make([]string, count, context.allocator)
	defer delete(names)
	written, error := retained_reference_universe_names({bedrock_known = true}, names)
	if !testing.expect(t, error == .None && written == count) {return}
	has_i128, has_calling_convention, has_subsystem := false, false, false
	for name, i in names {
		testing.expect(t, name != "" && name != "_")
		for earlier in names[:i] {testing.expect(t, earlier != name)}
		if name == "i128" {has_i128 = true}
		if name == "ODIN_DEFAULT_CALLING_CONVENTION" {has_calling_convention = true}
		if name == "ODIN_WINDOWS_SUBSYSTEM" {has_subsystem = true}
	}
	testing.expect(t, has_i128 && has_calling_convention && has_subsystem)
	bedrock_count, bedrock_error := retained_reference_universe_names({bedrock_known = true, bedrock = true}, names)
	testing.expect_value(t, bedrock_error, Error.None)
	testing.expect_value(t, bedrock_count, count - 6)
	for name in names[:bedrock_count] {
		testing.expect(t, name != "i128" && name != "u128" &&
		                  name != "i128le" && name != "u128le" &&
		                  name != "i128be" && name != "u128be")
	}
}

// Reference: m3decl_runtime_builtin_visibility.
@(test)
retained_universe_declaration_preserves_identity_and_shadowing :: proc(t: ^testing.T) {
	snapshot, snapshot_error := source.create_snapshot(1, "runtime", "make", context.allocator)
	if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
	defer source.destroy_snapshot(&snapshot)
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	runtime, _ := artifact_scope(artifact, universe, .Package)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	original, original_error := artifact_symbol(artifact, "make", runtime, .Procedure, 0, false, {1, 0, 4})
	if !testing.expect_value(t, original_error, Error.None) {return}
	if !testing.expect_value(t, retained_universe_add_declaration(checker, original, snapshot), Error.None) {return}
	if !testing.expect_value(t, retained_universe_add_declaration(checker, original, snapshot), Error.None) {return}
	found, lookup_error := retained_lookup_checked({checker = checker, scope = file}, "make", nil)
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, original)
	qualified, _, qualified_error := lookup_package_member(artifact, runtime, "make")
	testing.expect_value(t, qualified_error, Error.None)
	testing.expect_value(t, qualified, original)
	shadow, shadow_error := artifact_symbol(artifact, "make", pkg, .Constant, 0, false, {1, 0, 4})
	if !testing.expect_value(t, shadow_error, Error.None) {return}
	found, lookup_error = retained_lookup_checked({checker = checker, scope = file}, "make", nil)
	testing.expect_value(t, lookup_error, Error.None)
	testing.expect_value(t, found, shadow)
}

@(test)
retained_universe_binds_supplied_reference_profile :: proc(t: ^testing.T) {
	flags := [?]Retained_Universe_Flag_Value{
		{.Debug, false}, {.Disable_Assert, false}, {.No_Bounds_Check, false},
		{.No_Type_Assert, false}, {.No_CRT, false}, {.Use_Separate_Modules, false},
		{.Test, false}, {.Foreign_Error_Procedures, false}, {.Valgrind_Support, false},
		{.LLVM_F16_Supported, false},
	}
	strings := [?]Retained_Universe_String_Value{
		{.Vendor, "vendor"}, {.Version, "version"}, {.Root, "root"},
		{.Build_Project_Name, "project"}, {.Microarchitecture, "microarchitecture"},
		{.Version_Hash, "hash"},
	}
	for bedrock in ([2]bool{false, true}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, scope_error := artifact_scope(artifact, 0, .Universe)
		if !testing.expect_value(t, scope_error, Error.None) {return}
		metadata := Retained_Universe_Metadata{
			bedrock_known = true, bedrock = bedrock,
			nil_allocator_known = true, panic_allocator_known = true,
			build_mode = .Executable, subtarget = .Default, error_pos_style = .Default,
			optimization = .None, windows_subsystem = .Unknown,
			flags = flags[:], strings = strings[:], sanitizer_known = true,
			minimum_os_known = true, compile_timestamp_known = true,
		}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, metadata), Error.None) {return}
		count, count_error := retained_reference_universe_names(metadata, nil)
		if !testing.expect_value(t, count_error, Error.Too_Small) {return}
		names := make([]string, count, context.allocator)
		defer delete(names)
		written, names_error := retained_reference_universe_names(metadata, names)
		if !testing.expect(t, names_error == .None && written == count) {return}
		data := (^Retained_Checker_Data)(checker)
		testing.expect_value(t, len(data.universe), count)
		for name in names {
			symbol, lookup_error := lookup_name(artifact, universe, name)
			if !testing.expectf(t, lookup_error == .None, "missing universe binding %s", name) {continue}
			_, operand_error := retained_universe_operand(checker, symbol)
			testing.expect_value(t, operand_error, Error.None)
		}
	}
}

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
	description := target.windows_amd64()
	testing.expect_value(t, retained_initialize_universe(checker, universe, {}, {}), Error.Invalid_Value)
	testing.expect_value(t, retained_initialize_universe(checker, pkg, description, {}), Error.Invalid_Scope)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None) {return}
	testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.Invalid_Value)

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
	entry_symbol, _ := lookup_name(artifact, file, "ODIN_NO_ENTRY_POINT")
	entry_value, _ := retained_universe_operand(checker, entry_symbol)
	entry_exact := (^Retained_Checker_Data)(checker).values[int(entry_value.exact) - 1].value
	testing.expect_value(t, entry_exact.kind, Exact_Kind.Bool)
	testing.expect(t, !entry_exact.boolean)
	rtti_symbol, _ := lookup_name(artifact, file, "ODIN_NO_RTTI")
	rtti_value, _ := retained_universe_operand(checker, rtti_symbol)
	rtti_exact := (^Retained_Checker_Data)(checker).values[int(rtti_value.exact) - 1].value
	testing.expect_value(t, rtti_exact.kind, Exact_Kind.Bool)
	testing.expect(t, !rtti_exact.boolean)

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

@(test)
retained_universe_target_constants_copy_input :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	description := target.windows_amd64()
	storage: [7]u8
	copy(storage[:], description.operating_system)
	description.operating_system = string(storage[:])
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, description, {no_entry_point = true, no_rtti = true}), Error.None) {return}
	storage[0] = 'X'
	for entry in ([3]struct{name, value: string}{
		{"ODIN_OS_STRING", "windows"}, {"ODIN_ARCH_STRING", "amd64"}, {"ODIN_ENDIAN_STRING", "little"},
	}) {
		symbol, lookup_error := lookup_name(artifact, universe, entry.name)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect_value(t, operand_error, Error.None) {return}
		basic, basic_error := retained_basic_info(artifact, operand.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.String)
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		testing.expect_value(t, value.kind, Exact_Kind.String)
		testing.expect_value(t, value.string_value, entry.value)
	}
	symbol, _ := lookup_name(artifact, universe, "ODIN_NO_ENTRY_POINT")
	operand, _ := retained_universe_operand(checker, symbol)
	value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
	testing.expect_value(t, value.kind, Exact_Kind.Bool)
	testing.expect(t, value.boolean)
	rtti_symbol, _ := lookup_name(artifact, universe, "ODIN_NO_RTTI")
	rtti_operand, _ := retained_universe_operand(checker, rtti_symbol)
	rtti := (^Retained_Checker_Data)(checker).values[int(rtti_operand.exact) - 1].value
	testing.expect_value(t, rtti.kind, Exact_Kind.Bool)
	testing.expect(t, rtti.boolean)
}

// Reference: m3decl_universe_identity and recorded reference identity output.
@(test)
retained_universe_identity_requires_injected_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	duplicate := [?]Retained_Universe_String_Value{{.Vendor, "a"}, {.Vendor, "b"}}
	invalid := [?]Retained_Universe_String_Value{{.Invalid, ""}}
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {strings = duplicate[:]}), Error.Invalid_Value)
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {strings = invalid[:]}), Error.Invalid_Value)
	storage := [?]u8{'a', 'b', 'c'}
	strings := [?]Retained_Universe_String_Value{
		{.Vendor, string(storage[:])}, {.Version, "selected-version"},
		{.Root, "selected-root"}, {.Build_Project_Name, "project"}, {.Version_Hash, ""},
	}
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {strings = strings[:]}), Error.None) {return}
	storage[0] = 'x'
	for example in ([?]struct {name, expected: string}{
		{"ODIN_VENDOR", "abc"}, {"ODIN_VERSION", "selected-version"},
		{"ODIN_ROOT", "selected-root"}, {"ODIN_BUILD_PROJECT_NAME", "project"},
		{"ODIN_VERSION_HASH", ""},
	}) {
		symbol, lookup_error := lookup_name(artifact, universe, example.name)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect_value(t, operand_error, Error.None) {return}
		basic, basic_error := retained_basic_info(artifact, operand.type)
		testing.expect(t, basic_error == .None && basic.untyped == .String && operand.mode == .Constant)
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		testing.expect(t, value.kind == .String && value.string_value == example.expected)
	}
	missing, absent_error := lookup_name(artifact, universe, "ODIN_MICROARCH_STRING")
	if testing.expect_value(t, absent_error, Error.None) {
		_, value_error := retained_universe_operand(checker, missing)
		testing.expect_value(t, value_error, Error.Unresolved)
	}
}

// Reference: m3decl_universe_integer_default and a minimum-OS object build.
@(test)
retained_universe_integer_requires_injected_values :: proc(t: ^testing.T) {
	for known in ([?]bool{false, true}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {minimum_os_version = 1}), Error.Invalid_Value)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {compile_timestamp = 1}), Error.Invalid_Value)
		metadata := Retained_Universe_Metadata{}
		if known {
			metadata.minimum_os_known, metadata.minimum_os_version = true, 140201
			metadata.compile_timestamp_known, metadata.compile_timestamp = true, min(i64)
		}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, metadata), Error.None) {return}
		for example in ([?]struct {name, expected: string}{
			{"ODIN_MINIMUM_OS_VERSION", "140201"},
			{"ODIN_COMPILE_TIMESTAMP", "-9223372036854775808"},
		}) {
			symbol, lookup_error := lookup_name(artifact, universe, example.name)
			if !known {
				if testing.expect_value(t, lookup_error, Error.None) {
					_, value_error := retained_universe_operand(checker, symbol)
					testing.expect_value(t, value_error, Error.Unresolved)
				}
				continue
			}
			if !testing.expect_value(t, lookup_error, Error.None) {return}
			operand, operand_error := retained_universe_operand(checker, symbol)
			if !testing.expect_value(t, operand_error, Error.None) {return}
			basic, basic_error := retained_basic_info(artifact, operand.type)
			testing.expect(t, basic_error == .None && basic.untyped == .Integer && operand.mode == .Constant)
			value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
			testing.expect(t, value.kind == .Integer && value.components[0].text == example.expected)
		}
	}
}

// Reference: m3decl_bedrock_default and m3decl_bedrock_flag.
@(test)
retained_universe_bedrock_requires_explicit_mode :: proc(t: ^testing.T) {
	for example in ([?]struct {known, enabled: bool}{{false, false}, {true, false}, {true, true}}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		metadata := Retained_Universe_Metadata{bedrock_known = example.known, bedrock = example.enabled}
		if !example.known {
			testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {bedrock = true}), Error.Invalid_Value)
		}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, metadata), Error.None) {return}
		for name in ([?]string{"i128", "u128", "i128le", "u128le", "i128be", "u128be"}) {
			symbol, type_error := lookup_name(artifact, universe, name)
			expected := Error.Unresolved if example.enabled else Error.None
			testing.expect_value(t, type_error, expected)
			if !example.known && type_error == .None {
				_, value_error := retained_universe_operand(checker, symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
		}
		_, ordinary_error := lookup_name(artifact, universe, "i64")
		testing.expect_value(t, ordinary_error, Error.None)
		symbol, lookup_error := lookup_name(artifact, universe, "ODIN_BEDROCK")
		if !example.known {
			if testing.expect_value(t, lookup_error, Error.None) {
				_, value_error := retained_universe_operand(checker, symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
			continue
		}
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		value, value_error := retained_universe_operand(checker, symbol)
		if !testing.expect_value(t, value_error, Error.None) {return}
		basic, basic_error := retained_basic_info(artifact, value.type)
		testing.expect_value(t, basic_error, Error.None)
		testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
		testing.expect_value(t, value.mode, Addressing_Mode.Constant)
		exact := (^Retained_Checker_Data)(checker).values[int(value.exact) - 1].value
		testing.expect(t, exact.kind == .Bool && exact.boolean == example.enabled)
	}
}

// Reference: m3decl_allocator_default, m3decl_allocator_nil and m3decl_allocator_panic.
@(test)
retained_universe_allocator_flags_require_explicit_modes :: proc(t: ^testing.T) {
	for example in ([?]struct {known, enabled: bool}{{false, false}, {true, false}, {true, true}}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		metadata := Retained_Universe_Metadata{
			nil_allocator_known = example.known, nil_allocator = example.enabled,
			panic_allocator_known = example.known, panic_allocator = example.enabled,
		}
		if !example.known {
			testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {nil_allocator = true}), Error.Invalid_Value)
			testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {panic_allocator = true}), Error.Invalid_Value)
		}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, metadata), Error.None) {return}
		for name in ([2]string{"ODIN_DEFAULT_TO_NIL_ALLOCATOR", "ODIN_DEFAULT_TO_PANIC_ALLOCATOR"}) {
			symbol, lookup_error := lookup_name(artifact, universe, name)
			if !example.known {
				if testing.expect_value(t, lookup_error, Error.None) {
					_, value_error := retained_universe_operand(checker, symbol)
					testing.expect_value(t, value_error, Error.Unresolved)
				}
				continue
			}
			if !testing.expect_value(t, lookup_error, Error.None) {return}
			operand, operand_error := retained_universe_operand(checker, symbol)
			if !testing.expect_value(t, operand_error, Error.None) {return}
			basic, basic_error := retained_basic_info(artifact, operand.type)
			testing.expect(t, basic_error == .None && basic.untyped == .Bool && operand.mode == .Constant)
			exact := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
			testing.expect(t, exact.kind == .Bool && exact.boolean == example.enabled)
		}
	}
}

// Reference: m3decl_build_mode_default and m3decl_build_mode_config.
@(test)
retained_universe_build_mode_uses_selected_output :: proc(t: ^testing.T) {
	for example in ([?]struct {mode: Retained_Build_Mode, name, number: string}{
		{.Unknown, "", ""}, {.Executable, "Executable", "0"}, {.Dynamic, "Dynamic", "1"},
		{.Static, "Static", "2"}, {.Object, "Object", "3"}, {.Assembly, "Assembly", "4"},
		{.LLVM_IR, "LLVM_IR", "5"},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		if example.mode == .Unknown {
			testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {build_mode = Retained_Build_Mode(255)}), Error.Invalid_Value)
		}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {build_mode = example.mode}), Error.None) {return}
		symbol, lookup_error := lookup_name(artifact, universe, "ODIN_BUILD_MODE")
		if example.mode == .Unknown {
			if testing.expect_value(t, lookup_error, Error.None) {
				_, value_error := retained_universe_operand(checker, symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
			continue
		}
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect(t, operand_error == .None && operand.mode == .Constant) {return}
		member, member_error := retained_enum_member(artifact, operand.type, example.name)
		if !testing.expect_value(t, member_error, Error.None) {return}
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		member_exact, exact_error := retained_enum_member_exact(checker, operand.type, member)
		if !testing.expect_value(t, exact_error, Error.None) {return}
		member_value := (^Retained_Checker_Data)(checker).values[int(member_exact) - 1].value
		testing.expect(t, value.kind == .Integer && value.components[0].text == example.number &&
		                  member_value.components[0].text == example.number)
	}
}

// Reference: m3decl_universe_optimization and object builds for each mode.
@(test)
retained_universe_optimization_uses_selected_level :: proc(t: ^testing.T) {
	for example in ([?]struct {mode: Retained_Optimization_Mode, member, number: string}{
		{.Unknown, "", ""}, {.None, "None", "-1"}, {.Minimal, "Minimal", "0"},
		{.Size, "Size", "1"}, {.Speed, "Speed", "2"}, {.Aggressive, "Aggressive", "3"},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {optimization = Retained_Optimization_Mode(255)}), Error.Invalid_Value)
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {optimization = example.mode}), Error.None) {return}
		symbol, lookup_error := lookup_name(artifact, universe, "ODIN_OPTIMIZATION_MODE")
		if example.mode == .Unknown {
			if testing.expect_value(t, lookup_error, Error.None) {
				_, value_error := retained_universe_operand(checker, symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
			continue
		}
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect(t, operand_error == .None && operand.mode == .Constant) {return}
		member, member_error := retained_enum_member(artifact, operand.type, example.member)
		if !testing.expect_value(t, member_error, Error.None) {return}
		member_exact, exact_error := retained_enum_member_exact(checker, operand.type, member)
		if !testing.expect_value(t, exact_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		testing.expect_value(t, data.values[int(operand.exact) - 1].value.components[0].text, example.number)
		testing.expect_value(t, data.values[int(member_exact) - 1].value.components[0].text, example.number)
	}
}

// Reference: m3decl_universe_subsystem and selected object builds.
@(test)
retained_universe_selected_subsystem :: proc(t: ^testing.T) {
	for example in ([?]struct {selection: Retained_Windows_Subsystem, member, number, spelling: string}{
		{.Unspecified, "", "", ""}, {.Unknown, "Unknown", "0", ""},
		{.Console, "Console", "2", "CONSOLE"}, {.Windows, "Windows", "9", "WINDOWS"},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {windows_subsystem = Retained_Windows_Subsystem(255)}), Error.Invalid_Value)
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {windows_subsystem = example.selection}), Error.None) {return}
		symbol, lookup_error := lookup_name(artifact, universe, "ODIN_WINDOWS_SUBSYSTEM")
		string_symbol, string_error := lookup_name(artifact, universe, "ODIN_WINDOWS_SUBSYSTEM_STRING")
		if example.selection == .Unspecified {
			if testing.expect_value(t, lookup_error, Error.None) {
				_, value_error := retained_universe_operand(checker, symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
			if testing.expect_value(t, string_error, Error.None) {
				_, value_error := retained_universe_operand(checker, string_symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
			continue
		}
		if !testing.expect_value(t, lookup_error, Error.None) || !testing.expect_value(t, string_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		string_operand, string_operand_error := retained_universe_operand(checker, string_symbol)
		if !testing.expect(t, operand_error == .None && string_operand_error == .None) {return}
		data := (^Retained_Checker_Data)(checker)
		testing.expect_value(t, data.values[int(operand.exact) - 1].value.components[0].text, example.number)
		testing.expect_value(t, data.values[int(string_operand.exact) - 1].value.string_value, example.spelling)
		for name, i in ([?]string{
			"Unknown", "Boot_Application", "Console", "EFI_Application", "EFI_Boot_Service_Driver",
			"EFI_Rom", "EFI_Runtime_Driver", "Native", "Posix", "Windows", "Windows_CE",
		}) {
			member, member_error := retained_enum_member(artifact, operand.type, name)
			if !testing.expect_value(t, member_error, Error.None) {return}
			exact, exact_error := retained_enum_member_exact(checker, operand.type, member)
			if !testing.expect_value(t, exact_error, Error.None) {return}
			digits: [32]u8
			testing.expect_value(t, data.values[int(exact) - 1].value.components[0].text, render_u64(u64(i), digits[:]))
		}
	}
}

// Reference: m3decl_universe_selection_default and m3decl_universe_selection_unix.
@(test)
retained_universe_selected_subtarget_and_error_style :: proc(t: ^testing.T) {
	for example in ([?]struct {
		subtarget: Retained_Platform_Subtarget,
		style: Retained_Error_Pos_Style,
		subtarget_member, subtarget_value, style_member, style_value: string,
	}{
		{.Unknown, .Unknown, "", "", "", ""},
		{.Default, .Default, "Default", "0", "Default", "0"},
		{.iPhone, .Unix, "iPhone", "1", "Unix", "1"},
		{.iPhoneSimulator, .Unknown, "iPhoneSimulator", "2", "", ""},
		{.Android, .Unknown, "Android", "3", "", ""},
		{.Playdate, .Unknown, "Playdate", "4", "", ""},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {subtarget = Retained_Platform_Subtarget(255)}), Error.Invalid_Value)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {error_pos_style = Retained_Error_Pos_Style(255)}), Error.Invalid_Value)
		metadata := Retained_Universe_Metadata{subtarget = example.subtarget, error_pos_style = example.style}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, metadata), Error.None) {return}
		for selected in ([?]struct {name, member, number: string}{
			{"ODIN_PLATFORM_SUBTARGET", example.subtarget_member, example.subtarget_value},
			{"ODIN_ERROR_POS_STYLE", example.style_member, example.style_value},
		}) {
			symbol, lookup_error := lookup_name(artifact, universe, selected.name)
			if len(selected.member) == 0 {
				if testing.expect_value(t, lookup_error, Error.None) {
					_, value_error := retained_universe_operand(checker, symbol)
					testing.expect_value(t, value_error, Error.Unresolved)
				}
				continue
			}
			if !testing.expect_value(t, lookup_error, Error.None) {return}
			operand, operand_error := retained_universe_operand(checker, symbol)
			if !testing.expect(t, operand_error == .None && operand.mode == .Constant) {return}
			member, member_error := retained_enum_member(artifact, operand.type, selected.member)
			if !testing.expect_value(t, member_error, Error.None) {return}
			exact, exact_error := retained_enum_member_exact(checker, operand.type, member)
			if !testing.expect_value(t, exact_error, Error.None) {return}
			data := (^Retained_Checker_Data)(checker)
			testing.expect_value(t, data.values[int(operand.exact) - 1].value.components[0].text, selected.number)
			testing.expect_value(t, data.values[int(exact) - 1].value.components[0].text, selected.number)
		}
	}
}

// Reference: m3decl_universe_policy_default, m3decl_universe_policy_enabled and m3decl_universe_policy_foreign.
@(test)
retained_universe_policy_flags_require_supplied_values :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	duplicates := [?]Retained_Universe_Flag_Value{{.Debug, true}, {.Debug, false}}
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {flags = duplicates[:]}), Error.Invalid_Value)
	invalid := [?]Retained_Universe_Flag_Value{{.Invalid, false}}
	testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {flags = invalid[:]}), Error.Invalid_Value)
	flags := [?]Retained_Universe_Flag_Value{
		{.Debug, true}, {.Disable_Assert, false}, {.No_Bounds_Check, true}, {.No_Type_Assert, false},
		{.No_CRT, true}, {.Use_Separate_Modules, false}, {.Test, true}, {.Foreign_Error_Procedures, false},
		{.LLVM_F16_Supported, false},
	}
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {flags = flags[:]}), Error.None) {return}
	flags[0].value = false
	for example in ([?]struct {name: string, value: bool}{
		{"ODIN_DEBUG", true}, {"ODIN_DISABLE_ASSERT", false},
		{"ODIN_NO_BOUNDS_CHECK", true}, {"ODIN_NO_TYPE_ASSERT", false},
		{"ODIN_NO_CRT", true}, {"ODIN_USE_SEPARATE_MODULES", false},
		{"ODIN_TEST", true}, {"ODIN_FOREIGN_ERROR_PROCEDURES", false},
		{"__ODIN_LLVM_F16_SUPPORTED", false},
	}) {
		symbol, lookup_error := lookup_name(artifact, universe, example.name)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect(t, operand_error == .None && operand.mode == .Constant) {return}
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		testing.expect(t, value.kind == .Bool && value.boolean == example.value)
	}
	missing, absent_error := lookup_name(artifact, universe, "ODIN_VALGRIND_SUPPORT")
	if testing.expect_value(t, absent_error, Error.None) {
		_, value_error := retained_universe_operand(checker, missing)
		testing.expect_value(t, value_error, Error.Unresolved)
	}
}

// Reference: m3decl_universe_sanitizer_default and selected sanitizer object builds.
@(test)
retained_universe_sanitizer_requires_selected_mask :: proc(t: ^testing.T) {
	for example in ([?]struct {known: bool, mask: u32, text: string}{
		{false, 0, ""}, {true, 0, "0"}, {true, 1, "1"},
		{true, 2, "2"}, {true, 4, "4"}, {true, 7, "7"},
	}) {
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {sanitizer_mask = 1}), Error.Invalid_Value)
		testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, {sanitizer_known = true, sanitizer_mask = 8}), Error.Invalid_Value)
		metadata := Retained_Universe_Metadata{sanitizer_known = example.known, sanitizer_mask = example.mask}
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}, metadata), Error.None) {return}
		symbol, lookup_error := lookup_name(artifact, universe, "ODIN_SANITIZER_FLAGS")
		if !example.known {
			if testing.expect_value(t, lookup_error, Error.None) {
				_, value_error := retained_universe_operand(checker, symbol)
				testing.expect_value(t, value_error, Error.Unresolved)
			}
			continue
		}
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect(t, operand_error == .None && operand.mode == .Constant) {return}
		value := (^Retained_Checker_Data)(checker).values[int(operand.exact) - 1].value
		testing.expect(t, value.kind == .Integer && value.components[0].text == example.text)
		data, data_error := artifact_data(artifact)
		if !testing.expect_value(t, data_error, Error.None) {return}
		named := data.types[int(operand.type) - 1]
		if !testing.expect_value(t, named.kind, Type_Kind.Distinct) {return}
		set := data.types[int(named.elem_a) - 1]
		backing, backing_error := retained_basic_info(artifact, set.elem_b)
		testing.expect(t, set.kind == .Bit_Set && set.retained_bit_set && set.count == 3 &&
		                  backing_error == .None && backing.typed == .U32)
		for member_name, i in ([?]string{"Address", "Memory", "Thread"}) {
			member, member_error := retained_enum_member(artifact, set.elem_a, member_name)
			if !testing.expect_value(t, member_error, Error.None) {return}
			exact, exact_error := retained_enum_member_exact(checker, set.elem_a, member)
			if !testing.expect_value(t, exact_error, Error.None) {return}
			member_value := (^Retained_Checker_Data)(checker).values[int(exact) - 1].value
			digits: [32]u8
			testing.expect_value(t, member_value.components[0].text, render_u64(u64(i), digits[:]))
		}
		_, hidden_error := lookup_name(artifact, universe, "Odin_Sanitizer_Flag")
		testing.expect_value(t, hidden_error, Error.Unresolved)
		rendered, render_ok := render_member_nominal(artifact, operand.type, context.allocator)
		if testing.expect(t, render_ok) {
			testing.expect_value(t, rendered, "Odin_Sanitizer_Flags")
			delete(rendered)
		}
	}
}

// Reference: m3decl_target_enums.
@(test)
retained_universe_target_enums_match_explicit_target :: proc(t: ^testing.T) {
	artifact, artifact_error := create_artifact(context.allocator)
	if !testing.expect_value(t, artifact_error, Error.None) {return}
	defer destroy_artifact(&artifact)
	checker, checker_error := create_retained_checker(artifact, context.allocator)
	if !testing.expect_value(t, checker_error, Error.None) {return}
	defer destroy_retained_checker(&checker)
	universe, _ := artifact_scope(artifact, 0, .Universe)
	pkg, _ := artifact_scope(artifact, universe, .Package)
	file, _ := artifact_scope(artifact, pkg, .File)
	if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
	types: [4]Type_ID
	for example, i in ([?]struct {name, field, other_field, number, type_name: string}{
		{"ODIN_OS", "Windows", "Linux", "1", "Odin_OS_Type"},
		{"ODIN_ARCH", "amd64", "arm64", "1", "Odin_Arch_Type"},
		{"ODIN_ENDIAN", "Little", "Big", "0", "Odin_Endian_Type"},
		{"ODIN_DEFAULT_CALLING_CONVENTION", "Odin", "CDecl", "1", "Odin_Calling_Convention"},
	}) {
		symbol, lookup_error := lookup_name(artifact, file, example.name)
		if !testing.expect_value(t, lookup_error, Error.None) {return}
		operand, operand_error := retained_universe_operand(checker, symbol)
		if !testing.expect_value(t, operand_error, Error.None) ||
		   !testing.expect_value(t, operand.mode, Addressing_Mode.Constant) {return}
		types[i] = operand.type
		member, member_error := retained_enum_member(artifact, operand.type, example.field)
		if !testing.expect_value(t, member_error, Error.None) {return}
		member_exact, exact_error := retained_enum_member_exact(checker, operand.type, member)
		if !testing.expect_value(t, exact_error, Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		value := data.values[int(operand.exact) - 1].value
		member_value := data.values[int(member_exact) - 1].value
		testing.expect_value(t, value.kind, Exact_Kind.Integer)
		testing.expect_value(t, value.components[0].text, example.number)
		testing.expect_value(t, member_value.components[0].text, example.number)
		_, other_error := retained_enum_member(artifact, operand.type, example.other_field)
		testing.expect_value(t, other_error, Error.None)
		_, hidden_error := lookup_name(artifact, file, example.type_name)
		testing.expect_value(t, hidden_error, Error.Unresolved)
		rendered, render_ok := render_member_nominal(artifact, operand.type, context.allocator)
		if testing.expect(t, render_ok) {
			testing.expect_value(t, rendered, example.type_name)
			delete(rendered)
		}
	}
	convention, _ := retained_enum_underlying((^Artifact_Data)(artifact), types[3])
	data := (^Artifact_Data)(artifact)
	members := 0
	blank_found := false
	for entry in data.enum_values {
		if entry.owner != convention {continue}
		members += 1
		symbol := data.symbols[int(entry.symbol) - 1]
		if pool_text(data, symbol.name_off, symbol.name_len) == "_" {
			blank_found = true
			value := data.constants[int(entry.value) - 1]
			testing.expect_value(t, pool_text(data, value.text_off, value.text_len), "8")
		}
	}
	testing.expect(t, members == 14 && blank_found)
	for left in 0..<len(types) {
		for right in left + 1..<len(types) {
			equal, equal_error := types_equal(artifact, types[left], types[right])
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, !equal)
		}
	}
}
