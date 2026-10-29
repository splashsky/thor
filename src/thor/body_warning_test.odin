package thor

import "core:testing"

@(test)
body_warning_does_not_hide_semantic_error :: proc(t: ^testing.T) {
	text := "package main\nmain :: proc() {\n S :: struct #align 16 {x: u8}\n _ = missing\n}\n"
	bundle := check_text("main.odin", text, context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, bundle.finding_count, 2)
	if bundle.finding_count == 2 {
		testing.expect_value(t, bundle.messages[0].severity, .Warning)
		testing.expect_value(t, bundle.messages[1].severity, .Error)
		testing.expect_value(t, bundle.messages[1].message, "Undeclared name: missing")
	}
}

@(test)
body_many_warnings_do_not_hide_semantic_error :: proc(t: ^testing.T) {
	text := "package main\nmain :: proc() {\n S :: struct { a: struct #align 1 {}, b: struct #align 1 {}, c: struct #align 1 {}, d: struct #align 1 {}, e: struct #align 1 {}, f: struct #align 1 {}, g: struct #align 1 {}, h: struct #align 1 {}, i: struct #align 1 {} }\n _ = missing\n}\n"
	bundle := check_text("main.odin", text, context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, bundle.finding_count, 10)
	if bundle.finding_count == 10 {
		testing.expect_value(t, bundle.messages[9].message, "Undeclared name: missing")
	}
}
