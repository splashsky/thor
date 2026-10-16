package parser

import "../diagnostic"
import "core:testing"

@(test)
mixed_parameter_forms_keep_names_types_and_inferred_defaults :: proc(t: ^testing.T) {
	for text in ([?]string{
		"proc(a := 1) -> int { return a }",
		"proc(a: int, b := 2) -> int { return a + b }",
		"proc(string, y: int) -> int { return y }",
		"proc(int, x: string) -> string { return x }",
		"proc($T: typeid = int) -> $T { return 1 }",
		"proc(using int) -> int { return 1 }",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 1)
		}
		destroy_expression_fixture(&f)
	}
	for text in ([?]string{
		"proc() -> (a, b: int)", "proc() -> (ok := true)",
		"proc(a: int, b := 2) -> int", "proc(string, y: int) -> int",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_field_forms_keep_named_unnamed_and_shared_roles :: proc(t: ^testing.T) {
	for text in ([?]string{
		"struct{string, x: int}", "struct{int, int}", "struct{string}",
		"struct{using x: int}", "union{int, string}",
	}) {
		f: Expression_Fixture
		if make_expression(t, text, &f, type_context = true) {
			testing.expect(t, !f.result.has_errors, text)
			testing.expect_value(t, f.result.region_count, 0)
		}
		destroy_expression_fixture(&f)
	}
}

@(test)
mixed_declaration_findings_identify_lone_names_and_shared_defaults :: proc(t: ^testing.T) {
	Example :: struct {text, code: string, type_context: bool}
	for example in ([?]Example{
		{"proc(x: int, string) -> int { return x }", "PAR038", false},
		{"proc() -> (a: int = 1, string)", "PAR038", true},
		{"proc(a, b = 1) -> int { return a }", "PAR042", false},
		{"proc(a, b := 1) -> int { return a }", "PAR039", false},
		{"proc(string, y := 2) -> int { return y }", "PAR039", false},
		{"struct{x: int, string}", "PAR080", true},
		{"struct{x: int = 1}", "PAR034", true},
		{"struct{x := 1}", "PAR034", true},
		{"struct{x, y := 1}", "PAR034", true},
	}) {
		f: Expression_Fixture
		if make_expression(t, example.text, &f, type_context = example.type_context) {
			testing.expect(t, f.result.has_errors, example.text)
			testing.expect_value(t, f.messages[0].code, example.code)
			testing.expect_value(t, f.messages[0].severity, diagnostic.Severity.Error)
		}
		destroy_expression_fixture(&f)
	}
}
