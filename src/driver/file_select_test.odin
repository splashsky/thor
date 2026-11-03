package driver

import "../source"
import "../lexer"
import "../parser"
import "../target"
import "core:testing"

// Runs one source text through the check pass with an explicit
// target description, mirroring check_source. The description
// selects which configuration names mint: Windows/amd64 answers
// the build-identity conditions, while the default description
// mints nothing and keeps the undeclared path.
@(private="package")
check_source_with_description :: proc(t: ^testing.T, c: ^check_case, text: string, description: target.Description) -> (Check_Result, bool) {
	snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {
		return {}, false
	}
	defer source.destroy_snapshot(&snapshot)
	lexical, lexical_error := lexer.scan(snapshot, c.raw[:], c.probe[:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {
		return {}, false
	}
	normalized, normalize_error := parser.normalize_input(snapshot, c.raw[:lexical.token_count], c.input[:], c.probe[:])
	if !testing.expect_value(t, normalize_error, parser.Input_Error.None) {
		return {}, false
	}
	workspace, workspace_error := parser.create_expression_workspace(normalized.token_count, context.allocator)
	if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {
		return {}, false
	}
	defer parser.destroy_expression_workspace(&workspace)
	parse_text := make([]u8, 16384, context.allocator)
	defer delete(parse_text)
	outlined, outline_error := parser.parse_file(snapshot, c.raw[:lexical.token_count], c.input[:normalized.token_count], c.outline[:], c.probe[:], c.notes[:], parse_text, decode_parser_text, context.allocator)
	if !testing.expect_value(t, outline_error, parser.Expression_Error.None) {
		return {}, false
	}
	if outlined.has_errors {return check_parse_findings(c, outlined), true}
	if !testing.expect(t, !lexical.has_errors && !normalized.has_errors) {
		return {}, false
	}
	parsed, ok := create_parsed_unit(context.allocator)
	if !testing.expect(t, ok) {return {}, false}
	defer destroy_parsed_unit(&parsed)
	unit := unit_file(snapshot, c.input[:normalized.token_count], c.raw[:lexical.token_count], c.outline[:outlined.node_count], c.probe[:], c.digits[:], c.strings[:], parsed)
	if !testing.expect(t, unit.api_ok && unit.complete && !unit.has_errors) {return {}, false}
	result := check_unit(snapshot, c.input[:normalized.token_count], c.raw[:lexical.token_count], c.outline[:outlined.node_count], outlined, workspace, description, context.allocator, c.nodes[:], c.digits[:], c.strings[:], c.messages[:], c.labels[:], c.notes[:], c.pool[:], parsed)
	return result, true
}

@(private="package")
select_description :: proc() -> target.Description {
	description := default_check_description()
	description.operating_system = "windows"
	description.architecture = "amd64"
	return description
}

@(test)
file_when_true_selects_then_branch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen true {\nX :: 1\n} else {\nX :: 2\n}\nmain :: proc() {\n_ = X\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_false_selects_else_branch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen false {\nX :: 1\n} else {\nX :: 2\n}\nmain :: proc() {\n_ = X\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_os_selects_matching_branch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_OS == .Windows {\nX :: 1\n} else {\nX :: 2\n}\nmain :: proc() {\n_ = X\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_chain_selects_final_else :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_DEBUG {\nA :: 1\n} else when ODIN_OS == .Linux {\nA :: 2\n} else {\nA :: 3\n}\nmain :: proc() {\n_ = A\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_arch_selects_matching_branch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_ARCH == .amd64 {\nR :: 1\n} else {\nR :: 2\n}\nmain :: proc() {\n_ = R\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_debug_selects_else_by_default :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_DEBUG {\nD :: 1\n} else {\nD :: 2\n}\nmain :: proc() {\n_ = D\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_not_equal_selects_taken_branch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_OS != .Linux {\nN :: 1\n} else {\nN :: 2\n}\nmain :: proc() {\n_ = N\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_optimization_selects_minimal :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_OPTIMIZATION_MODE == .Minimal {\nO :: 1\n} else {\nO :: 2\n}\nmain :: proc() {\nwhen O == 1 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_optimization_skips_size :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_OPTIMIZATION_MODE == .Size {\nO :: 1\n} else {\nO :: 2\n}\nmain :: proc() {\nwhen O == 2 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_subsystem_selects_console :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_WINDOWS_SUBSYSTEM == .Console {\nS :: 1\n} else {\nS :: 2\n}\nmain :: proc() {\nwhen S == 1 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_build_mode_selects_executable :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_BUILD_MODE == .Executable {\nB :: 1\n} else {\nB :: 2\n}\nmain :: proc() {\nwhen B == 1 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_subtarget_selects_default :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_PLATFORM_SUBTARGET == .Default {\nP :: 1\n} else {\nP :: 2\n}\nmain :: proc() {\nwhen P == 1 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_error_pos_selects_default :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_ERROR_POS_STYLE == .Default {\nE :: 1\n} else {\nE :: 2\n}\nmain :: proc() {\nwhen E == 1 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_bool_flags_select_taken_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen !ODIN_DISABLE_ASSERT {\nA :: 1\n} else {\nA :: 2\n}\nwhen !ODIN_DEFAULT_TO_NIL_ALLOCATOR {\nB :: 10\n} else {\nB :: 20\n}\nwhen !ODIN_DEFAULT_TO_PANIC_ALLOCATOR {\nC :: 100\n} else {\nC :: 200\n}\nwhen !ODIN_NO_CRT {\nD :: 1000\n} else {\nD :: 2000\n}\nmain :: proc() {\nwhen A + B + C + D == 1111 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_more_bool_flags_select_taken_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen !ODIN_TEST {\nE :: 1\n} else {\nE :: 2\n}\nwhen !ODIN_VALGRIND_SUPPORT {\nF :: 10\n} else {\nF :: 20\n}\nwhen !ODIN_NO_BOUNDS_CHECK {\nG :: 100\n} else {\nG :: 200\n}\nwhen !ODIN_NO_TYPE_ASSERT {\nH :: 1000\n} else {\nH :: 2000\n}\nmain :: proc() {\nwhen E + F + G + H == 1111 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_rest_bool_flags_select_taken_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_USE_SEPARATE_MODULES {\nI :: 1\n} else {\nI :: 2\n}\nwhen !ODIN_FOREIGN_ERROR_PROCEDURES {\nJ :: 10\n} else {\nJ :: 20\n}\nwhen !ODIN_NO_RTTI {\nK :: 100\n} else {\nK :: 200\n}\nwhen !ODIN_BEDROCK {\nL :: 1000\n} else {\nL :: 2000\n}\nmain :: proc() {\nwhen I + J + K + L == 1111 {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_string_constants_select_taken_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_VENDOR == \"odin\" {\nA :: \"v\"\n} else {\nA :: \"x\"\n}\nwhen ODIN_OS_STRING == \"windows\" {\nB :: \"w\"\n} else {\nB :: \"x\"\n}\nwhen ODIN_ARCH_STRING == \"amd64\" {\nC :: \"a\"\n} else {\nC :: \"x\"\n}\nmain :: proc() {\nwhen A + B + C == \"vwa\" {\n_ = 1\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_more_string_constants_select_taken_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_ENDIAN_STRING == \"little\" {\nD :: \"l\"\n} else {\nD :: \"x\"\n}\nwhen ODIN_WINDOWS_SUBSYSTEM_STRING == \"CONSOLE\" {\nE :: \"c\"\n} else {\nE :: \"x\"\n}\nwhen ODIN_MINIMUM_OS_VERSION == 0 {\nF :: 1\n} else {\nF :: 2\n}\nmain :: proc() {\nwhen F == 1 {\n_ = D + E\n} else {\n_ = nosuch_selection\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_subsystem_selects_unknown_without_windows :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_WINDOWS_SUBSYSTEM == .Unknown {\nS :: 1\n} else {\nS :: 2\n}\nmain :: proc() {\n_ = S\n}\n", default_check_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_user_constant_selects_after_fixpoint :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen C {\nU :: 1\n} else {\nU :: 2\n}\nC :: true\nmain :: proc() {\n_ = U\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_when_untaken_name_reports_at_use :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen false {\n\tA :: 1\n}\nmain :: proc() {\n\t_ = A;\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: A")
}

@(test)
file_when_variable_condition_reports_non_constant :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nx : int = 1\nwhen x == 1 {\nC :: 1\n}\nmain :: proc() {\n_ = C\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Non-constant condition in 'when' statement")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: C")
}

@(test)
file_when_integer_condition_reports_non_boolean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen 1 {\nC :: 1\n}\nmain :: proc() {\n_ = C\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Non-boolean condition in 'when' statement")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: C")
}

@(test)
file_when_undeclared_condition_reports_name :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen undefined_name {\nA :: 1\n} else {\nB :: 2\n}\nmain :: proc() {\n_ = A\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: A")
}

@(test)
file_when_unknown_os_keeps_undeclared_path :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nwhen ODIN_OS == .Windows {\nX :: 1\n} else {\nX :: 2\n}\nmain :: proc() {\n_ = X\n}\n", default_check_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: ODIN_OS")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: X")
}

@(test)
file_config_shadowed_by_user_declaration :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nODIN_OS :: 1\nmain :: proc() {\n_ = ODIN_OS\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_signature_declares_and_calls :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\nfoo :: proc() ---\n}\nmain :: proc() {\nfoo()\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_variable_declares_and_reads :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\nbar : i32\n}\nmain :: proc() {\n_ = bar\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_procedure_body_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign {\nf :: proc() {}\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "A foreign procedure cannot have a body")
}

@(test)
foreign_variable_default_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign {\nx : int = 17\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "A foreign variable declaration cannot have a default value")
}

@(test)
foreign_literal_reports_only_procedures :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign {\nn :: 17\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Only procedures and variables are allowed to be in a foreign block, got basic literal")
}

@(test)
foreign_bare_signature_reports_with_note :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign {\nf :: proc(x : int) -> int\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Only procedures and variables are allowed to be in a foreign block, got procedure type")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tDid you forget to append '---' to the procedure?")
}

@(test)
foreign_missing_library_reports_undeclared :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign xyz {\nf :: proc() ---\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: xyz")
}

@(test)
foreign_plain_import_cannot_name_library :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nimport libc \"core:c\"\nforeign libc {\nf :: proc() ---\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'libc' cannot be used as a library name")
}

@(test)
foreign_import_path_missing_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import lib {\nmissing\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: missing")
}

@(test)
foreign_import_path_number_reports_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import lib {\n17\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Expected a constant string value, got value of type 'untyped integer'")
}

@(test)
foreign_import_path_constant_string_passes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\npath :: \"system:example\"\nforeign import lib {\npath\n}\nmain :: proc() {}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_local_block_selects_and_calls :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign {\nf :: proc() ---\n}\nf()\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_local_file_import_matches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nmain :: proc() {\nforeign libc {\nf :: proc() ---\n}\nf()\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_local_when_selects_config_branch :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign {\nwhen ODIN_OS == .Windows {\nw :: proc() ---\n} else {\nw :: proc() ---\n}\n}\nw()\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_local_missing_library_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign lib {\nf :: proc() ---\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: lib")
}

@(test)
foreign_local_signature_defaults_use_signature_tree :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { foreign { f :: proc(x: int = 1) --- }; _ = f }\n", ""},
		{"package main\nmain :: proc() { foreign { f :: proc(x: int = false) --- }; _ = f }\n", "Cannot convert untyped value 'false' to 'int' from 'untyped bool' - Did you want '{}'?"},
		{"package main\nmain :: proc() { foreign { f :: proc(x: int = missing) --- }; _ = f }\n", "Undeclared name: missing"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source_with_description(t, &c, item.text, select_description())
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 0 if item.message == "" else 1
		if testing.expect_value(t, result.diagnostics, count) && count == 1 {
			testing.expect_value(t, c.messages[0].message, item.message)
		}
	}
}

@(test)
foreign_local_reported_type_error_keeps_binding_for_recovery :: proc(t: ^testing.T) {
	cases := [?]struct {text, first, second: string}{
		{"package main\nmain :: proc() { foreign { x: Missing }; _ = x; _ = x }\n", "Undeclared name: Missing", ""},
		{"package main\nmain :: proc() { foreign { x: ^Missing }; x = nil }\n", "Undeclared name: Missing", ""},
		{"package main\nmain :: proc() { foreign { x: Missing; y: Other }; _ = x; _ = y }\n", "Undeclared name: Missing", "Undeclared name: Other"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source_with_description(t, &c, item.text, select_description())
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 1 if item.second == "" else 2
		if testing.expect_value(t, result.diagnostics, count) {
			testing.expect_value(t, c.messages[0].message, item.first)
			if count == 2 {testing.expect_value(t, c.messages[1].message, item.second)}
		}
	}
}

@(test)
foreign_local_array_bounds_report_before_invalid_binding_uses :: proc(t: ^testing.T) {
	cases := [?]struct {text, first, second: string}{
		{"package main\nmain :: proc() { foreign { x: [1 / 0]int }; _ = x }\n", "Division by zero not allowed", ""},
		{"package main\nmain :: proc() { foreign { x: [3 % 0]int } }\n", "Division by zero through '%' not allowed", ""},
		{"package main\nmain :: proc() { foreign { x: ^[1 / 0]int }; _ = x }\n", "Division by zero not allowed", ""},
		{"package main\nmain :: proc() { foreign { f :: proc(p: ^[1 / 0]int) --- }; _ = f }\n", "Division by zero not allowed", ""},
		{"package main\nmain :: proc() { foreign { f :: proc(a: [1 / 0]int, b: [2 / 0]int) --- }; _ = f }\n", "Division by zero not allowed", "Division by zero not allowed"},
		{"package main\nmain :: proc() { foreign { f :: proc(a: ^[1 / 0]int, b: [2 / 0]int) --- }; _ = f }\n", "Division by zero not allowed", "Division by zero not allowed"},
		{"package main\nmain :: proc() { foreign { x: [1 / 0]Missing }; _ = x }\n", "Division by zero not allowed", "Undeclared name: Missing"},
		{"package main\nmain :: proc() { foreign { x: [(1 / 0) + (2 / 0)]int }; _ = x }\n", "Division by zero not allowed", "Division by zero not allowed"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source_with_description(t, &c, item.text, select_description())
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 1 if item.second == "" else 2
		if testing.expect_value(t, result.diagnostics, count) {
			testing.expect_value(t, c.messages[0].message, item.first)
			if count == 2 {testing.expect_value(t, c.messages[1].message, item.second)}
		}
	}
}

@(test)
foreign_local_variable_default_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign {\nx : int = 1\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "A foreign variable declaration cannot have a default value")
}

@(test)
foreign_local_if_reports_whole_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign { if true {} }\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Foreign blocks only allow procedure and variable declarations")
}

@(test)
foreign_local_multiline_if_reports_point :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign {\nif true {\n}\n}\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Foreign blocks only allow procedure and variable declarations")
	testing.expect_value(t, c.messages[0].primary.end, c.messages[0].primary.start + 1)
}

@(test)
foreign_local_import_reports_during_parsing :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nmain :: proc() {\nforeign import lib \"system:example\"\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: You cannot use foreign import within a procedure. This must be done at the file scope")
}

@(test)
foreign_linkage_invalid_reports_kinds :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\n@(linkage=\"bogus\")\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Invalid linkage 'bogus'. Valid kinds:")
}

@(test)
foreign_linkage_internal_proc_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\n@(linkage=\"internal\")\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "A foreign procedure may not have an \"internal\" linkage")
}

@(test)
foreign_attributed_signature_declares :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\n@(link_name=\"sym\", linkage=\"strong\")\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
foreign_export_procedure_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\n@(export)\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "A foreign procedure cannot have an 'export' tag")
}

@(test)
foreign_init_signature_reports_shape :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\n@(init)\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "@(init) procedures must have a signature type with no parameters nor results, got proc \"cdecl\" (int)")
}

@(test)
foreign_require_results_void_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"system:c\"\nforeign libc {\n@(require_results)\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'require_results' is not needed on a procedure with no results")
}

@(test)
foreign_import_empty_single_reports_statement :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source_with_description(t, &c, "package main\nforeign import libc \"\"\nforeign libc {\nfoo :: proc(x: int) ---\n}\nmain :: proc() {\nfoo(1)\n}\n", select_description())
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Invalid import path: ''")
}
