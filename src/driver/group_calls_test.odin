package driver

import "core:testing"

// Single-member procedure groups route to the member's call
// path under the group name: concrete members check through the
// direct call path, generic members through the generic path
// with inference and body walks. Anything else (empty groups,
// several members, unresolvable members) keeps the unchecked
// path.

@(test)
group_single_concrete_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_int :: proc(x: int) -> int {\nreturn x + 1\n}\nf :: proc{f_int}\nmain :: proc() {\na := f(3, 4)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Too many arguments for 'f', expected 1 arguments, got 2")
}

@(test)
group_single_concrete_conversion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_int :: proc(x: int) -> int {\nreturn x + 1\n}\nf :: proc{f_int}\nmain :: proc() {\na := f(\"s\")\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
}

@(test)
group_single_concrete_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_int :: proc(x: int) -> int {\nreturn x + 1\n}\nf :: proc{f_int}\nmain :: proc() {\na := f(3)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_single_generic_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_poly :: proc(x: $T) -> T {\nreturn undefined_name\n}\nf :: proc{f_poly}\nmain :: proc() {\na := f(\"s\")\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}

@(test)
group_single_generic_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_poly :: proc(x: $T) -> T {\nreturn x\n}\nf :: proc{f_poly}\nmain :: proc() {\na := f(1, 2)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Too many arguments for 'f', expected 1 arguments, got 2")
}

@(test)
group_single_generic_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_poly :: proc(x: $T) -> T {\nreturn x\n}\nf :: proc{f_poly}\nmain :: proc() {\na := f(3)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_multi_generic_body_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf_int :: proc(x: int) -> int {\nreturn x + 1\n}\nf_poly :: proc(x: $T) -> T {\nreturn undefined_name\n}\nf :: proc{f_int, f_poly}\nmain :: proc() {\na := f(\"s\")\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}

@(test)
group_empty_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd :: proc{}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "PAR147")
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Expected a least 1 argument in a procedure group")
}

@(test)
group_empty_with_call_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd :: proc{}\nmain :: proc() {\na := add(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "PAR147")
}

@(test)
group_call_entry_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nadd :: proc{add_int(1)}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a valid entity name in procedure group, got call expression")
}

@(test)
group_literal_entry_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd :: proc{\"s\"}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a valid entity name in procedure group, got basic literal")
}

@(test)
group_paren_entry_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nadd :: proc{(add_int)}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a valid entity name in procedure group, got parentheses expression")
}

@(test)
group_unary_entry_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd :: proc{-1}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a valid entity name in procedure group, got unary expression")
}

@(test)
group_binary_entry_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd :: proc{1 + 2}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a valid entity name in procedure group, got binary expression")
}

@(test)
group_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nadd :: proc{add_int, add_int}\nmain :: proc() {\na := add(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Previous use of `add_int` in procedure group")
}

@(test)
group_duplicate_triple_reports_twice :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nadd :: proc{add_int, add_int, add_int}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[1].code, "SEM030")
}

@(test)
group_undeclared_member_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nadd :: proc{add_int, undefined_member}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_member")
}

@(test)
group_const_member_reports_entity :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx :: 1\nadd :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure entity")
}

@(test)
group_nil_member_reports_entity :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd :: proc{nil}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure entity")
}

@(test)
group_group_member_reports_identifier :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nsub :: proc{add_int}\nadd :: proc{sub}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a valid entity name in procedure group, got identifier")
}

@(test)
group_body_use_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\ng := proc{add_int}\n_ = g\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Illegal use of a procedure group")
}

@(test)
group_infer_use_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nx := proc{add_int}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Illegal use of a procedure group")
}

@(test)
group_infer_empty_reports_only_empty :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nadd_int :: proc(x: int) -> int {\nreturn x\n}\nx := proc{}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "PAR147")
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Expected a least 1 argument in a procedure group")
}

@(test)
group_illegal_skips_member_validation :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := proc{undefined_q}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Illegal use of a procedure group")
}

@(test)
group_multi_winner_value_flows :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32) -> i32 {\nreturn a\n}\nmix_b :: proc(a: string) -> string {\nreturn a\n}\nmix :: proc{mix_a, mix_b}\ntake_i32 :: proc(x: i32) {\n}\nmain :: proc() {\na := mix(3)\ntake_i32(a)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_multi_winner_type_checks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32) -> i32 {\nreturn a\n}\nmix_b :: proc(a: string) -> string {\nreturn a\n}\nmix :: proc{mix_a, mix_b}\ntake_string :: proc(x: string) {\n}\nmain :: proc() {\na := mix(3)\ntake_string(a)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'a' of type 'i32' to 'string' in a procedure argument")
}

@(test)
group_multi_void_value_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32) {\n}\nmix_b :: proc(a: string) {\n}\nmix :: proc{mix_a, mix_b}\nmain :: proc() {\na := mix(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'mix(1)' call does not return a value and cannot be used as a value")
}

@(test)
group_multi_void_statement_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32) {\n}\nmix_b :: proc(a: string) {\n}\nmix :: proc{mix_a, mix_b}\nmain :: proc() {\nmix(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_multi_no_match_reports_head :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32, b: i64) {\n}\nmix_b :: proc(a: i64, b: i32) {\n}\nmix :: proc{mix_a, mix_b}\nmain :: proc() {\nmix(\"x\", \"y\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
}

@(test)
group_multi_ambiguous_reports_head :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32, b: i64) {\n}\nmix_b :: proc(a: i64, b: i32) {\n}\nmix :: proc{mix_a, mix_b}\nmain :: proc() {\nmix(1, 2)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Ambiguous procedure group call 'mix' that match with the given arguments")
}

@(test)
group_member_int_reports_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : int = 1\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got int")
}

@(test)
group_member_string_reports_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : string = \"s\"\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got string")
}

@(test)
group_member_pointer_reports_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : ^int = nil\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got ^int")
}

@(test)
group_member_named_reports_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{a: int}\nx : S = S{a = 1}\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got S")
}

@(test)
group_member_map_reports_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : map[string]int = nil\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got map[string]int")
}

@(test)
group_member_union_reports_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : union{int, string} = 1\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got union {int, string}")
}

@(test)
group_member_alias_resolves_spelling :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMy_Int :: int\nx : My_Int = 1\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Expected a procedure, got int")
}

@(test)
group_proc_variable_routes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: int) {\n}\nx : proc(a: int) = p\ng :: proc{x}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_dup_shape_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32) -> i32 {\nreturn a\n}\nq :: proc(a: i32) -> i32 {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\na := mix(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Overloaded procedure 'p' has the same type as another procedure in the procedure group 'mix'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
}

@(test)
group_dup_params_reports_results :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32) -> i32 {\nreturn a\n}\nq :: proc(a: i32) -> i64 {\nreturn 1\n}\nmix :: proc{p, q}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Overloaded procedure 'p' has the same parameters but different results in the procedure group 'mix'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
}

@(test)
group_dup_triple_reports_notes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32) -> i32 {\nreturn a\n}\nq :: proc(a: i32) -> i32 {\nreturn a\n}\nr :: proc(a: i32) -> i32 {\nreturn a\n}\nmix :: proc{p, q, r}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Overloaded procedure 'p' has the same type as another procedure in the procedure group 'mix'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
}

@(test)
group_dup_generic_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ng_a :: proc(a: $T) -> T {\nreturn a\n}\ng_b :: proc(a: $U) -> U {\nreturn a\n}\nmix :: proc{g_a, g_b}\nmain :: proc() {\nmix(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Overloaded procedure 'g_a' has the same type as another procedure in the procedure group 'mix'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
}

@(test)
group_dup_call_routes_first :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32) -> i32 {\nreturn a\n}\nq :: proc(a: i32) -> i64 {\nreturn 1\n}\nmix :: proc{p, q}\nmain :: proc() {\na := mix(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
}

@(test)
group_dup_bad_call_surfaces :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32, b: i64) -> i32 {\nreturn a\n}\nq :: proc(a: i32, b: i64) -> i32 {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\nmix(\"s\", \"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Overloaded procedure 'p' has the same type as another procedure in the procedure group 'mix'")
}

@(test)
group_forward_member_routes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc{g_poly}\ng_poly :: proc(x: $T) -> T {\nreturn undefined_name\n}\nmain :: proc() {\na := f(\"s\")\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}

@(test)
group_multi_default_member_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32, b: i32 = 7) -> i32 {\nreturn a\n}\nq :: proc(a: string) -> string {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\nmix(1, 2, 3)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
}

@(test)
group_multi_composite_member_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: [4]i32) -> i32 {\nreturn a[0]\n}\nq :: proc(a: string) -> string {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\nmix(1, 2, 3)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
}

@(test)
group_multi_splat_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: [4]i32) -> i32 {\nreturn a[0]\n}\nq :: proc(a: string) -> string {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\nmix(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_multi_generic_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nc_int :: proc(a: i32) -> i32 {\nreturn a\n}\ng_poly :: proc(a: $T) -> T {\nreturn a\n}\nmix :: proc{c_int, g_poly}\nmain :: proc() {\na := mix(\"s\")\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_multi_generic_body_error_reports :: proc(t: ^testing.T) {
	// The winning instantiation walks exactly once and surfaces
	// its body finding. The inner message shape stays with the
	// operator conversion work: the reference reports the
	// `got`-shape at the operand span here.
	c: check_case
	result, ok := check_source(t, &c, "package main\nc_int :: proc(a: i32) -> i32 {\nreturn a\n}\ng_poly :: proc(a: $T) -> T {\nbad := a + 1\nreturn bad\n}\nmix :: proc{c_int, g_poly}\nmain :: proc() {\na := mix(\"s\")\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
}

@(test)
group_multi_generic_no_match_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nc_int :: proc(a: i32) -> i32 {\nreturn a\n}\ng_poly :: proc(a: $T) -> T {\nreturn a\n}\nmix :: proc{c_int, g_poly}\nmain :: proc() {\nmix(1, 2, 3)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
}

@(test)
group_multi_generic_failed_no_match_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32, b: i32) -> i32 {\nreturn a\n}\ng :: proc(a: $T, b: i32) -> T {\nreturn a\n}\nmix :: proc{p, g}\nmain :: proc() {\nmix(\"s\", \"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
}

@(test)
group_multi_two_failures_no_match_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32, b: i32) -> i32 {\nreturn a\n}\nq :: proc(a: i32, b: string) -> i32 {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\nmix(\"s\", \"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'mix' that match with the given arguments")
}

@(test)
group_multi_concrete_priority_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nc_int :: proc(a: i32) -> i32 {\nreturn a\n}\ng_poly :: proc(a: $T) -> T {\nreturn a\n}\nmix :: proc{c_int, g_poly}\nmain :: proc() {\na := mix(1)\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
group_multi_folded_string_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc(a: i32, b: i32, c: i32) -> i32 {\nreturn a\n}\nq :: proc(a: string) -> string {\nreturn a\n}\nmix :: proc{p, q}\nmain :: proc() {\nmix(1, \"s\", 3.5)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'i32' from 'untyped string', got \"s\"")
	testing.expect_value(t, c.messages[1].code, "SEM015")
	testing.expect_value(t, c.messages[1].message, "'3.5' truncated to 'i32', got 7.0/2")
}

@(test)
group_pointer_suggestion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo_int :: proc(x: ^int) {\n}\nfoo_str :: proc(x: ^string) {\n}\nFoo :: proc{foo_int, foo_str}\nmain :: proc() {\ni := 42\nFoo(i)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "mismatched argument #1 in call to 'Foo'")
	testing.expect_value(t, len(c.messages[0].notes), 5)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion:")
	testing.expect_value(t, c.messages[0].notes[1], "\t\tFoo(&i)")
	testing.expect_value(t, c.messages[0].notes[2], "Did you mean one of the following overloads?")
}

@(test)
group_pointer_second_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nbar_int :: proc(a: int, x: ^int) {\n}\nbar_str :: proc(a: string, x: ^string) {\n}\nBar :: proc{bar_int, bar_str}\nmain :: proc() {\ni := 1\nj := 2\nBar(i, j)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "mismatched argument #2 in call to 'Bar'")
	testing.expect_value(t, c.messages[0].notes[1], "\t\tBar(i, &j)")
}

@(test)
group_single_pointer_hint_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo_int :: proc(x: ^int) {\n}\nFoo :: proc{foo_int}\nmain :: proc() {\ni := 42\nFoo(i)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'i' of type 'int' to '^int' in a procedure argument")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean `&i`")
}

@(test)
group_float_pointer_reports_plainly :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo_int :: proc(x: ^int) {\n}\nfoo_str :: proc(x: ^string) {\n}\nFoo :: proc{foo_int, foo_str}\nmain :: proc() {\nx := 1.5\nFoo(x)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "No procedures or ambiguous call for procedure group 'Foo' that match with the given arguments")
	testing.expect_value(t, c.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, c.messages[0].notes[1], "\t • f64")
}

@(test)
group_unevaluated_argument_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo_int :: proc(x: ^int) {\n}\nfoo_str :: proc(x: ^string) {\n}\nFoo :: proc{foo_int, foo_str}\nmain :: proc() {\nFoo(&42)\n}\n")
	if !ok {
		return
	}
	// Unevaluated arguments poison both trials into a clean tie:
	// the diagnostic must still render instead of failing the
	// pipeline, even though the unknowable bullet is omitted. The
	// address itself still reports the constant shape, matching
	// the reference's second error on this program.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Ambiguous procedure group call 'Foo' that match with the given arguments")
	testing.expect_value(t, c.messages[0].notes[0], "\tGiven argument types:")
	testing.expect_value(t, c.messages[1].code, "SEM010")
	testing.expect_value(t, c.messages[1].message, "Cannot take the pointer address of '42' which is a constant")
}
