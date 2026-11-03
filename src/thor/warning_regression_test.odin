package thor

import "core:testing"

import "../driver"

@(test)
promoted_warnings_count_toward_parse_budget :: proc(t: ^testing.T) {
	text := "package main\nA :: struct #field_align(2) {x: u8}\nB :: struct #align 2 {x: u8}\nmain :: proc() {}\n"
	os, arch := host_build_words()
	result := driver.compose_source("input.odin", text, context.allocator, driver.Build_Config{os, arch}, error_limit = 1, warnings_as_errors = true)
	defer driver.destroy_source_result(&result)
	testing.expect(t, result.has_errors && result.parse_phase)
	testing.expect_value(t, result.finding_count, 1)
	if result.finding_count == 1 {
		testing.expect_value(t, result.messages[0].severity, .Error)
		testing.expect_value(t, result.messages[0].message, "Syntax Error: #field_align has been deprecated in favour of #min_field_align")
	}
}

@(test)
warning_does_not_fail_check_pipeline :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\n\nS :: struct #align 16 {x: u8}\nmain :: proc() {}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, bundle.has_errors, false)
	testing.expect_value(t, bundle.finding_count, 1)
	if bundle.finding_count == 1 {
		testing.expect_value(t, bundle.messages[0].severity, .Warning)
	}
}

@(test)
aligned_struct_checks :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nS :: struct #align(16) {x: u8}\nmain :: proc() {}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
}

@(test)
warning_does_not_hide_later_semantic_error :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nS :: struct #align 16 {x: u8}\nx: int = \"wrong\"\nmain :: proc() {}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, bundle.finding_count, 2)
	if bundle.finding_count == 2 {
		testing.expect_value(t, bundle.messages[0].severity, .Warning)
		testing.expect_value(t, bundle.messages[1].severity, .Error)
	}
}

@(test)
many_warnings_do_not_exhaust_reparse :: proc(t: ^testing.T) {
	text := "package main\nS :: struct { a: struct #align 1 {}, b: struct #align 1 {}, c: struct #align 1 {}, d: struct #align 1 {}, e: struct #align 1 {}, f: struct #align 1 {}, g: struct #align 1 {}, h: struct #align 1 {}, i: struct #align 1 {} }\nmain :: proc() {}\n"
	bundle := check_text("main.odin", text, context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, bundle.has_errors, false)
	testing.expect_value(t, bundle.finding_count, 9)
}
