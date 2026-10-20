package driver

import "../diagnostic"
import "core:testing"

// Focused attribute and procedure-tag checking tests. Grammar
// retains ordered attribute chains and suffix tags without policy;
// these pin the semantic boundary: file/body traversal, entry
// applicability and values, duplicate processing order,
// result-use/deprecation call sites, and optional-result tags.

@(test)
file_attributed_declaration_checks_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\n@(require_results)\nf :: proc() -> int {\nreturn 1\n}\nmain :: proc() {\n_ = f()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.declarations, 2)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_attribute_duplicate_chain_reports_first_entry :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\n@require_results\n@require_results\nf :: proc() -> int {\nreturn 1\n}\nmain :: proc() {\n_ = f()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM032")
	testing.expect_value(t, c.messages[0].message, "Previous declaration of 'require_results'")
	testing.expect_value(t, c.messages[0].primary.start, u64(14))
}

@(test)
body_require_results_bare_call_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n@(require_results) f :: proc() -> int {\nreturn 1\n}\nf()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM032")
	testing.expect_value(t, c.messages[0].message, "'f' requires that its results must be handled")
	testing.expect_value(t, c.messages[0].primary.start, u64(81))
}

@(test)
procedure_tag_optional_arity_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf::proc()->int #optional_ok{return 3}\nmain::proc(){}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM033")
	testing.expect_value(t, c.messages[0].primary.start, u64(16))
}

@(test)
deprecated_call_warns_at_use_site :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\n@(deprecated = \"use g\")\nf :: proc() {\n}\nmain :: proc() {\nf()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM032")
	testing.expect_value(t, c.messages[0].severity, diagnostic.Severity.Warning)
	testing.expect_value(t, c.messages[0].message, "f is deprecated: use g")
	testing.expect_value(t, c.messages[0].primary.start, u64(70))
}
