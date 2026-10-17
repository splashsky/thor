package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(private="package")
check_case :: struct {
	messages: [64]diagnostic.Message,
	labels:   [64]diagnostic.Label,
	notes:    [64]string,
	pool:     [8192]u8,
	nodes:    [512]syntax.Node,
	digits:   [512]u8,
	strings:  [512]u8,
	raw:      [128]lexer.Token,
	input:    [128]parser.Input_Token,
	outline:  [128]syntax.Node,
	scratch:  [128]syntax.Token_Index,
	probe:    [128]diagnostic.Message,
}

// Runs one source text through scan, normalize, outline, and the
// declaration check pass, mirroring the command gate: the pass runs
// only on clean outlines. Returns the check result with findings in
// the case messages.
@(private="package")
check_source :: proc(t: ^testing.T, c: ^check_case, text: string) -> (Check_Result, bool) {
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
	outlined, outline_error := parser.outline(snapshot, c.input[:normalized.token_count], c.scratch[:], lexical.has_errors || normalized.has_errors, c.outline[:], c.probe[:])
	if !testing.expect_value(t, outline_error, parser.Outline_Error.None) {
		return {}, false
	}
	if !testing.expect(t, !outlined.has_errors && !lexical.has_errors && !normalized.has_errors) {
		return {}, false
	}
	result := check_unit(snapshot, c.input[:normalized.token_count], c.raw[:lexical.token_count], c.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, c.nodes[:], c.digits[:], c.strings[:], c.messages[:], c.labels[:], c.notes[:], c.pool[:])
	return result, true
}

@(test)
clean_declarations_check_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := 1\ny := x + 2\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.declarations, 2)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
typed_mismatch_reports_conversion :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : int = \"s\"\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, c.messages[0].primary.start, u64(23))
	testing.expect_value(t, c.messages[0].primary.end, u64(26))
}

@(test)
fraction_truncation_reports_got :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : int = 1.5\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'1.5' truncated to 'int', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(23))
	testing.expect_value(t, c.messages[0].primary.end, u64(26))
}

@(test)
duplicate_names_report_redeclaration :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := 1\nx := 2\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'x' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(20))
	testing.expect_value(t, c.messages[0].primary.end, u64(20))
	testing.expect(t, len(c.messages[0].labels) == 1, "redeclaration names its previous declaration")
}

@(test)
undeclared_uses_report_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ny := z + 1\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: z")
	testing.expect_value(t, c.messages[0].primary.start, u64(18))
	testing.expect_value(t, c.messages[0].primary.end, u64(19))
}

@(test)
nil_initializers_report_at_name :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := nil\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Invalid use of untyped nil in variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(13))
	testing.expect_value(t, c.messages[0].primary.end, u64(13))
}

@(test)
blank_values_report_use :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ny := _ + 1\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "'_' cannot be used as a value")
}

@(test)
zero_and_const_declarations_check :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : int\nk :: 42\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.declarations, 2)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
forward_references_resolve_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ny := x + 1\nx := 1\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
undeclared_types_report_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx : foo = 1\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: foo")
	testing.expect_value(t, c.messages[0].primary.start, u64(17))
	testing.expect_value(t, c.messages[0].primary.end, u64(20))
}

@(test)
call_values_stay_unchecked :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := foo()\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 1)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
findings_order_by_source_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := 1\nx : int = \"s\"\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[1].code, "SEM016")
}

@(test)
generic_calls_check_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(value: $T) -> T { return value }\nx := identity(3)\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
generic_call_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(value: $T) -> T { return value }\nx := identity(3, 4)\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Too many arguments for 'identity', expected 1 arguments, got 2")
}

@(test)
generic_redeclared_variables_report :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(x: $T, y: $T) -> T { return x }\nw := identity(1, 2)\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'T' in this scope")
}

@(test)
index_into_array_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\narr : [3]int\nx := arr[1]\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
index_out_of_bounds_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\narr : [3]int\nx := arr[5]\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '5' is out of bounds range 0..<3, got 5")
}

@(test)
index_forward_arrays_resolve_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := arr[1]\narr : [3]int\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
index_non_indexable_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nn := 3\nx := n[0]\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Cannot index 'n' of type 'int'")
}

@(test)
select_fields_check_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns : struct{x, y: int}\na := s.x\nb := s.y\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 3)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
select_missing_field_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns : struct{x: int}\na := s.z\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'s' of type 'the operand type' has no field 'z'")
}

@(test)
select_forward_structs_resolve_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\na := s.x\ns : struct{x: int}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
select_nested_structs_check :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns : struct{p: struct{q: int}}\na := s.p.q\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
select_pointer_bases_dereference :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np : ^struct{x: int}\na := p.x\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
select_using_fields_stay_unchecked :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns : struct{using x: int}\na := s.x\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 0)
	testing.expect_value(t, result.skipped, 2)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_positional_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1, 2}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_keyed_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = 1}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_unknown_field_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = 1, z = 2}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Unknown field 'z' in structure literal")
}

@(test)
composite_duplicate_field_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = 1, x = 2}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Duplicate field 'x' in structure literal")
}

@(test)
composite_mixture_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1, y = 2}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Mixture of 'field = value' and value elements in a literal is not allowed")
	testing.expect_value(t, c.messages[1].code, "SEM027")
	testing.expect_value(t, c.messages[1].message, "Too few values in structure literal, expected 2, got 1")
}

@(test)
composite_too_few_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Too few values in structure literal, expected 2, got 1")
}

@(test)
composite_too_many_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1, 2, 3}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Too many values in structure literal, expected 2, got 3")
}

@(test)
composite_conversion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = \"s\", y = 2}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
composite_undeclared_value_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = nowhere}\n_ = v\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nowhere")
}

@(test)
body_poisoned_declare_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nv := nowhere\n_ = v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nowhere")
}

@(test)
slice_bounds_check_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\narr : [5]int\na := arr[1:3]\nb := arr[:]\nc := arr[2:]\nd := arr[:4]\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 5)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
slice_out_of_bounds_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\narr : [5]int\na := arr[1:9]\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '9' is out of bounds range 0..=5, got 9")
}

@(test)
slice_forward_arrays_resolve_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\na := arr[1:3]\narr : [5]int\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
named_struct_types_declare_usable_types :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct{x, y: int}\nv : Vec\nw := v.x\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 3)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
builtin_aliases_name_types :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMy_Int :: int\nn : My_Int\nm := n + 1\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 3)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
forward_type_names_resolve_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv : Vec\nVec :: struct{x: int}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
constant_values_stay_constants :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nK :: 42\nk := K + 1\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
undefined_alias_names_report_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: Undefined\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: Undefined")
}

@(test)
body_return_completes_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: int) -> int {\nreturn x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 1)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_missing_return_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM023")
	testing.expect_value(t, c.messages[0].message, "Missing return statement at the end of the procedure 'f'")
}

@(test)
body_void_procedures_need_no_return :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 1)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_if_else_completes_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) -> int {\nif c {\nreturn 1\n} else {\nreturn 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_if_bad_condition_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nif 1 {\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM019")
	testing.expect_value(t, c.messages[0].message, "Non-boolean condition in 'if' statement")
}

@(test)
body_if_branch_error_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) {\nif c {\nreturn foo\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_if_locals_stay_in_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) {\nif c {\nx := 1\n_ = x\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_if_initializer_reaches_branches :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nif x := a + 1; x > 0 {\n_ = x\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_range_binds_loop_variables :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: [3]int) {\nfor x in a {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_range_hides_loop_variables :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: [3]int) {\nfor x in a {\n_ = x\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_range_uniterable_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nfor x in 5 {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
}

@(test)
body_range_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: [3]int) {\nfor x, y, z in a {\n_, _, _ = x, y, z\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[1].code, "SEM025")
}

@(test)
body_cstyle_scopes_initializer :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nfor i := 0; i < 10; i += 1 {\n_ = i\n}\n_ = i\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_for_bad_condition_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nfor 1 {\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Non-boolean condition in 'for' statement")
}

@(test)
body_infinite_loop_completes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nfor {\nreturn 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_break_needs_loop_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nbreak\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
}

@(test)
body_break_in_loop_diverges :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: [3]int) {\nfor x in a {\n_ = x\nbreak\ncontinue\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM026")
	testing.expect_value(t, c.messages[0].message, "Statements after this 'break' are never executed")
}

@(test)
body_switch_cases_check :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nswitch a {\ncase 1:\nx := 1\n_ = x\ncase 2:\n_ = 2\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_switch_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nswitch a {\ncase 1:\n_ = 1\ncase 1:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Duplicate case '1'")
}

@(test)
body_switch_case_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nswitch a {\ncase \"s\":\n_ = 1\ncase 2:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
body_switch_default_completes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) -> int {\nswitch a {\ncase 1, 2:\nreturn 1\ncase:\nreturn 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_switch_break_diverges :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nswitch a {\ncase 1:\nbreak\n_ = 1\ncase 2:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM026")
	testing.expect_value(t, c.messages[0].message, "Statements after this 'break' are never executed")
}

@(test)
body_switch_fallthrough_placement_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nswitch a {\ncase 1:\nfallthrough\n_ = 1\ncase 2:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
}

@(test)
body_switch_extra_default_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nswitch a {\ncase:\n_ = 1\ncase:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "multiple default clauses")
}

@(test)
body_switch_tagless_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a, b: int) {\nswitch {\ncase a > b:\n_ = 1\ncase a < b:\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_type_switch_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\n_ = v\ncase string:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_type_switch_partial_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\n#partial switch v in u {\ncase int:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_type_switch_unhandled_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Unhandled switch case: string")
}

@(test)
body_type_switch_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
		result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\n_ = v\ncase int:\n_ = v\ncase string:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Duplicate type case 'int'")
}

@(test)
body_type_switch_unknown_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\n_ = v\ncase f32:\n_ = v\ncase string:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Unknown variant type, got 'f32'")
}

@(test)
body_type_switch_bad_tag_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: int) {\nswitch v in x {\ncase int:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Invalid type for this type switch expression, got 'int'")
}

@(test)
body_type_switch_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\n_ = v\ncase string:\n_ = v\ncase nil:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_type_switch_binding_types :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\ny := v + 1\n_ = y\ncase string:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_type_switch_fallthrough_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\nfallthrough\ncase string:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "'fallthrough' statement not allowed within a type switch statement")
}

@(test)
body_type_switch_expected_type_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase 1:\n_ = v\ncase string:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Unhandled switch case: int")
	testing.expect_value(t, c.messages[1].code, "SEM021")
	testing.expect_value(t, c.messages[1].message, "Expected a type as a case, got 1")
}

@(test)
body_type_switch_default_dup_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc(u: Value) {\nswitch v in u {\ncase int:\n_ = v\ncase string:\n_ = v\ncase:\n_ = v\ncase:\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Multiple default clauses")
}

@(test)
body_label_break_outer_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int, b: [3]int) {\nouter: for x in b {\nswitch a {\ncase 1:\nbreak outer\n}\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_label_continue_outer_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int, b: [3]int) {\nouter: for x in b {\nswitch a {\ncase 1:\ncontinue outer\n}\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_label_undeclared_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nfor x in b {\nbreak nowhere\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nowhere")
}

@(test)
body_label_not_a_label_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nouter := 2\n_ = outer\nfor x in b {\nbreak outer\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "'outer' is not a label")
}

@(test)
body_label_continue_switch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) {\nsw: switch a {\ncase 1:\ncontinue sw\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Label 'sw' can only be used with 'break'")
}

@(test)
body_label_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nbl: for x in b {\n_ = x\n}\nbl: for y in b {\n_ = y\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Duplicate label with the name 'bl'")
}

@(test)
body_block_break_self_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nexit: {\nbreak exit\n}\n_ = 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_block_declaration_stays_scoped :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nexit: {\nx := 1\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_block_return_is_absorbed :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nexit: {\nreturn\n}\n_ = 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_block_break_outer_is_absorbed :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nouter: for x in b {\nexit: {\nbreak outer\n}\n_ = x\n}\n_ = 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_block_nested_inner_absorbs :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nexit: {\ninner: {\nbreak inner\n}\nbreak exit\n}\n_ = 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_blank_label_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\n_: for x in b {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "A label's name cannot be a blank identifier")
}

@(test)
body_blank_label_second_is_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\n_: for x in b {\n_ = x\n}\n_: for y in b {\n_ = y\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
}

@(test)
body_blank_branch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nfor x in b {\nbreak _\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "'_' cannot be used as a value")
}

@(test)
body_when_taken_leaks_declarations :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nwhen true {\nx := 1\n_ = x\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_when_untaken_hides_declarations :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nwhen false {\nx := 1\n_ = x\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
}

@(test)
body_when_untaken_skips_contents :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nwhen false {\nreturn foo\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_when_bad_condition_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nwhen 1 {\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM019")
	testing.expect_value(t, c.messages[0].message, "Non-boolean condition in 'when' statement")
}

@(test)
body_when_nonconstant_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) {\nwhen c {\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM019")
	testing.expect_value(t, c.messages[0].message, "Non-constant condition in 'when' statement")
}

@(test)
body_when_taken_return_completes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) -> int {\nwhen true {\nreturn 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_when_untaken_return_missing :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) -> int {\nwhen false {\nreturn 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM023")
}

@(test)
body_if_missing_else_missing_return :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(c: bool) -> int {\nif c {\nreturn 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM023")
}

@(test)
body_local_used_in_return_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int) -> int {\nx := a + 1\nx += 1\nreturn x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_undeclared_name_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn foo\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: foo")
}

@(test)
body_local_bad_conversion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx : int = \"s\"\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
}

@(test)
body_assign_bad_conversion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx := 1\nx = \"s\"\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
}

@(test)
body_assign_to_constant_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx :: 1\nx = 2\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
}

@(test)
body_shadow_file_name_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := 10\nf :: proc() -> int {\nx := 3\nreturn x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_forward_file_reference_resolves :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn z\n}\nz := 3\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_generic_call_arity_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(value: $T) -> T {\nreturn value\n}\nf :: proc() -> int {\nreturn identity(3)\n}\ng :: proc() -> int {\nreturn identity(3, 4)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
}

@(test)
body_defer_declaration_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\ndefer value := 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM022")
	testing.expect_value(t, c.messages[0].message, "You cannot defer a declaration")
}

@(test)
body_defer_value_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\ndefer 1 + 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM022")
	testing.expect_value(t, c.messages[0].message, "Expression is not used: '1 + 1'")
}

@(test)
body_defer_call_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(value: $T) -> T {\nreturn value\n}\nf :: proc() -> int {\ndefer identity(3)\nreturn 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_defer_grouped_call_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(value: $T) -> T {\nreturn value\n}\nf :: proc() -> int {\ndefer (identity(3))\nreturn 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_defer_assign_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx := 1\ndefer x = 2\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_defer_block_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx := 0\ndefer {\nx = 1\ny := x\n_ = y\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_defer_block_hides_declarations :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\ndefer {\ny := 1\n_ = y\n}\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: y")
}

@(test)
body_defer_block_return_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx := 0\ndefer {\nreturn\n}\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "'return' cannot be used within a defer statement")
}

@(test)
body_defer_block_labeled_branch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nouter: for x in b {\ndefer {\nbreak outer\n}\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "A labelled 'break' cannot be used within a 'defer'")
}

@(test)
body_defer_block_break_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\nfor x in b {\ndefer {\nbreak\n}\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "'break' only allowed in non-inline loops or 'switch' statements")
}

@(test)
body_defer_block_nested_loop_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(b: [3]int) {\ndefer {\nfor x in b {\n_ = x\nbreak\n}\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_unreachable_after_return_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nx := 1\nreturn x\nx += 1\nreturn x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM026")
	testing.expect_value(t, c.messages[0].message, "Statements after this 'return' are never executed")
}

@(test)
body_unreachable_after_bare_return_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nreturn\nx := 1\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM026")
}

@(test)
body_bare_return_valued_checks_on :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn\nx := 1\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Expected 1 return values, got 0")
}

@(test)
body_return_count_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn 1, 2\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Expected 1 return values, got 2")
}

@(test)
body_return_conversion_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn \"s\"\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
}

@(test)
body_return_void_value_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nreturn 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "No return values expected")
}

@(test)
body_return_value_is_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_named_result_assigns_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> (v: int) {\nv = 1\nreturn\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_compound_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\na, b := 1, 2\na, b += 3, 4\n_ = a\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Assignment operator '+=' requires single-valued operands")
}

@(test)
body_defer_call_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nidentity :: proc(value: $T) -> T {\nreturn value\n}\nf :: proc() {\ndefer identity(1, 2)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
}

@(test)
generic_forward_calls_resolve_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := identity(3)\nidentity :: proc(value: $T) -> T { return value }\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.checked, 2)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_union_declares_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc() {\na: Value = 7\nb: Value = \"s\"\ni := 7\nc: Value = i\nd: Value = nil\np: ^int = nil\n_ = a\n_ = b\n_ = c\n_ = d\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_union_declare_unlisted_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc() {\nc: Value = 1.5\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1.5' to 'Value' from 'untyped float'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	testing.expect_value(t, c.messages[0].notes[0], "'Value' is a union which only accepts the following types:")
	testing.expect_value(t, c.messages[0].notes[1], "\t'int' or 'string'")
}

@(test)
body_union_declare_ambiguous_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: union {u8, u16}\nf :: proc() {\na: A = 1\n_ = a\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'A' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	testing.expect_value(t, c.messages[0].notes[0], "Ambiguous type conversion to 'A', which variant did you mean:")
	testing.expect_value(t, c.messages[0].notes[1], "\t'u8' or 'u16'")
}

@(test)
body_union_declare_bool_close_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc() {\nc: Value = true\n_ = c\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'true' to 'int' from 'untyped bool'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_distinct_declare_suggests_cast :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct u8\nf :: proc() {\ny: u8 = 1\nx: D = y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'u8' to 'D' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
}

@(test)
body_distinct_return_suggests_cast :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct u8\nf :: proc() -> D {\ny: u8 = 1\nreturn y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'u8' to 'D' in return statement")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
}

@(test)
body_enum_declare_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum u8 {Red, Green = 4, Blue}\nf :: proc() {\nx: C = C.Blue\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_enum_declare_unlisted_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {Red, Green, Blue}\nf :: proc() {\nx: C = 1\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'C' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_enum_declare_typed_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {Red, Green, Blue}\nf :: proc() {\ny: u8 = 1\nx: C = y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'u8' to 'C' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_enum_declare_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {Red, Green}\nf :: proc() {\nx: C = nil\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_enum_return_value_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {Red, Green, Blue}\nf :: proc() -> C {\nreturn C.Green\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_enum_return_unlisted_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {Red, Green, Blue}\nf :: proc() -> C {\nreturn 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'C' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_enum_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {A, A}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM028")
	testing.expect_value(t, c.messages[0].message, "'A' is already declared in this enumeration")
}

@(test)
body_enum_bad_base_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum string {A}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM029")
	testing.expect_value(t, c.messages[0].message, "Base type for enumeration must be an integer")
}

@(test)
body_enum_select_missing_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC :: enum {Red, Green}\nf :: proc() {\nx := C.Nope\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "Type 'C' has no field 'Nope'")
}

@(test)
body_struct_type_select_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nf :: proc() {\ny: int = S.x\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "Type 'S' has no field 'x'")
}

@(test)
body_enum_body_scope_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nE :: enum {A, B = 4, C}\nx: E = E.C\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_generic_int_declare_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct int\nf :: proc() {\ny: int = 5\nx: D = y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'int' to 'D' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
}

@(test)
body_generic_uint_declare_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct uint\nf :: proc() {\ny: uint = 5\nx: D = y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'uint' to 'D' in a variable declaration")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type D")
}

@(test)
body_generic_int_return_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> u8 {\ny: int = 5\nreturn y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'int' to 'u8' in return statement")
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_generic_int_assign_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\ny: int = 5\nx: u8 = 1\nx = y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y' of type 'int' to 'u8' in assignment")
}

@(test)
body_const_typed_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nY: int : 5\nX: int : Y\nmain :: proc() {\n_ = X\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_typed_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nX: string : Y\nY: int : 5\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign 'Y' of type 'int' to 'string'")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value 'Y' of type 'int' to 'string' in a constant declaration")
}

@(test)
body_const_propagates :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nY :: 5\nf :: proc() {\nx: u8 = Y\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_chained_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: 3\nB :: A + 1\nf :: proc() {\nx: u8 = B\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_proc_binding_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nF: proc(int) -> int : apply\nmain :: proc() {\n_ = F\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
direct_call_argument_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\n_ = apply(\"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, c.messages[0].primary.start, u64(82))
	testing.expect_value(t, c.messages[0].primary.end, u64(85))
}

@(test)
direct_call_missing_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\napply()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Parameter 'x' of type 'int' is missing in procedure call")
	testing.expect_value(t, c.messages[0].primary.start, u64(72))
	testing.expect_value(t, c.messages[0].primary.end, u64(79))
}

@(test)
direct_call_overflow_reports_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\n_ = apply(1, 2)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Too many arguments for 'apply', expected 1 arguments, got 2")
	testing.expect_value(t, c.messages[0].primary.start, u64(76))
	testing.expect_value(t, c.messages[0].primary.end, u64(87))
}

@(test)
direct_call_named_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\n_ = apply(x = 1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
direct_call_named_unknown_reports_in_order :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\n_ = apply(y = 1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Parameter 'x' of type 'int' is missing in procedure call")
	testing.expect_value(t, c.messages[0].primary.start, u64(76))
	testing.expect_value(t, c.messages[0].primary.end, u64(88))
	testing.expect_value(t, c.messages[1].code, "SEM015")
	testing.expect_value(t, c.messages[1].message, "No parameter named 'y' for this procedure type")
	testing.expect_value(t, c.messages[1].primary.start, u64(82))
	testing.expect_value(t, c.messages[1].primary.end, u64(87))
}

@(test)
direct_call_named_duplicate_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nmain :: proc() {\n_ = apply(1, x = 2)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Duplicate parameter 'x' in procedure call")
	testing.expect_value(t, c.messages[0].primary.start, u64(85))
	testing.expect_value(t, c.messages[0].primary.end, u64(90))
}

@(test)
direct_call_default_bare_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int = 7) -> int {\nreturn x\n}\nmain :: proc() {\n_ = apply()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
direct_call_through_alias_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nF :: apply\nmain :: proc() {\n_ = F(\"s\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, c.messages[0].primary.start, u64(89))
	testing.expect_value(t, c.messages[0].primary.end, u64(92))
}

@(test)
direct_call_void_bare_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nmain :: proc() {\nnores(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
direct_call_multi_bare_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nmain :: proc() {\napply(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_proc_alias_carries_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nF :: apply\nx: int = F\nmain :: proc() {\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'F' of type 'proc(int) -> int' to 'int' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(75))
	testing.expect_value(t, c.messages[0].primary.end, u64(76))
}

@(test)
body_const_proc_multi_alias_carries_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> (int, bool) {\nreturn x, true\n}\nF :: apply\nx: int = F\nmain :: proc() {\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'F' of type 'proc(int) -> (int, bool)' to 'int' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(89))
	testing.expect_value(t, c.messages[0].primary.end, u64(90))
}

@(test)
body_const_proc_named_results_drop_names :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> (a: int, b: bool) {\nreturn x, true\n}\nF :: apply\nx: int = F\nmain :: proc() {\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'F' of type 'proc(int) -> (int, bool)' to 'int' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(95))
	testing.expect_value(t, c.messages[0].primary.end, u64(96))
}

@(test)
body_const_proc_void_alias_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnores :: proc(x: int) {\n}\nF :: nores\nmain :: proc() {\nF(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_proc_typed_goal_reports_single_shape :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nX: int : apply\nmain :: proc() {\n_ = X\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign 'apply' of type 'proc(int) -> int' to 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, c.messages[0].primary.end, u64(56))
}

@(test)
body_const_proc_variable_goal_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\napply :: proc(x: int) -> int {\nreturn x\n}\nx: int = apply\nmain :: proc() {\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'apply' of type 'proc(int) -> int' to 'int' in a variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, u64(64))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
body_const_nonconstant_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ny := 5\nX: string : y\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign 'y' of type 'int' to 'string'")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "'y' is not a compile-time known constant")
}

@(test)
body_const_untyped_into_typed_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ny :: 5\nX: string : y\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign 'y' of type 'untyped integer' to 'string'")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Cannot convert 'y' to 'string' from 'untyped integer', got 5")
}

@(test)
body_const_body_scope_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nY :: 5\nX: string : Y\n_ = X\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign 'Y' of type 'untyped integer' to 'string'")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Cannot convert 'Y' to 'string' from 'untyped integer', got 5")
}

@(test)
body_untyped_nil_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx := nil\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Invalid use of untyped nil in variable declaration")
	testing.expect_value(t, c.messages[0].primary.start, c.messages[0].primary.end)
}

@(test)
body_nil_assign_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\np: ^int\np = nil\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_nil_assign_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\nx := 0\nx = nil\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
}

@(test)
file_typed_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np: ^int = nil\nmain :: proc() {\n_ = p\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_return_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nget :: proc() -> ^int {\nreturn nil\n}\nget_value :: proc() -> Value {\nreturn nil\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_return_nil_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\nreturn nil\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
}

@(test)
body_return_union_unlisted_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string}\nf :: proc() -> Value {\nreturn 1.5\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM018")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1.5' to 'Value' from 'untyped float'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	testing.expect_value(t, c.messages[0].notes[0], "'Value' is a union which only accepts the following types:")
	testing.expect_value(t, c.messages[0].notes[1], "\t'int' or 'string'")
}

@(test)
body_distinct_declares_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct int\nP :: distinct ^int\nValue :: union {int, string}\nW :: distinct Value\nf :: proc() {\nx: D = 7\np: P = nil\nw: W = 7\nv: W = nil\n_ = x\n_ = p\n_ = w\n_ = v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_distinct_nil_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct int\nf :: proc() {\nx: D = nil\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'D' from 'untyped nil'")
}

@(test)
body_distinct_typed_mismatch_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct int\nf :: proc(y32: i32) {\nx: D = y32\n_ = x\n_ = y32\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'y32' of type 'i32' to 'D' in a variable declaration")
}

@(test)
body_nested_proc_label_boundary_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nexit: for {\nnested :: proc() {break exit}\nnested()\nbreak exit\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: exit")
}

@(test)
body_nested_proc_outer_variable_hidden_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nlimit := 3\nwork :: proc(n: int) -> int {\ntotal := n + limit\nreturn total\n}\n_ = limit\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: limit")
}

@(test)
body_nested_proc_sibling_constant_unchecked :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nhelp :: proc() {\n}\nwork :: proc() {\nhelp()\n}\nwork()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 1)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_nested_proc_missing_return_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nget :: proc() -> int {\n}\n_ = get\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM023")
	testing.expect_value(t, c.messages[0].message, "Missing return statement at the end of the procedure 'get'")
}

@(test)
file_untyped_nil_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := nil\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Invalid use of untyped nil in variable declaration")
}
