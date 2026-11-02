package thor

import "core:testing"
import "../platform"

@(private="package")
package_test_list :: proc(path: string, entries: []platform.Directory_Entry, pool: []u8) -> (int, platform.File_Error) {
	if path == "file" {return 0, .IO}
	if path == "empty" {return 0, .None}
	names := [?]string{"main.odin", "other.odin"}
	count := 1
	if path == "multiple" {count = 2}
	used := 0
	for i in 0..<count {
		if i >= len(entries) || used + len(names[i]) > len(pool) {return i, .Too_Many}
		copy(pool[used:], names[i])
		entries[i] = {string(pool[used:used + len(names[i])]), .File}
		used += len(names[i])
	}
	return count, .None
}

@(private="package")
package_test_read :: proc(path: string, output: []u8) -> (int, platform.File_Error) {
	text := "package main\nmain :: proc() {}\n"
	if len(output) < len(text) {return 0, .Too_Large}
	copy(output, text)
	return len(text), .None
}

@(private="package")
package_test_canonical :: proc(path: string, output: []u8) -> (int, platform.File_Error) {
	if len(output) < len(path) {return 0, .Too_Large}
	copy(output, path)
	return len(path), .None
}

@(private="package")
package_test_hash :: proc(bytes: []u8) -> u64 {return u64(len(bytes))}

@(test)
package_source_requires_one_regular_source_and_metadata :: proc(t: ^testing.T) {
	fs := platform.File_System{package_test_list, package_test_read, package_test_canonical, package_test_hash}
	contents: [128]u8
	identities: [256]u8
	status, name, size := package_source(fs, "single", ".odin", contents[:], identities[:])
	testing.expect_value(t, status, Package_Input_Result.Found)
	testing.expect_value(t, name, "single/main.odin")
	testing.expect_value(t, string(contents[:size]), "package main\nmain :: proc() {}\n")
	for path in ([?]string{"multiple", "empty"}) {
		failed, _, _ := package_source(fs, path, ".odin", contents[:], identities[:])
		testing.expect_value(t, failed, Package_Input_Result.Failed)
	}
	missing_suffix, _, _ := package_source(fs, "single", "", contents[:], identities[:])
	testing.expect_value(t, missing_suffix, Package_Input_Result.Failed)
	short_content: [1]u8
	too_large, _, _ := package_source(fs, "single", ".odin", short_content[:], identities[:])
	testing.expect_value(t, too_large, Package_Input_Result.Failed)
	short_identity: [2]u8
	too_long, _, _ := package_source(fs, "single", ".odin", contents[:], short_identity[:])
	testing.expect_value(t, too_long, Package_Input_Result.Failed)
	file, _, _ := package_source(fs, "file", ".odin", contents[:], identities[:])
	testing.expect_value(t, file, Package_Input_Result.Not_Directory)
}

@(test)
single_file_package_checks_the_entry_body :: proc(t: ^testing.T) {
	for text in ([?]string{"package main\nmain :: proc() {}\n", "package main\nmain :: proc() { x := 1; _ = x }\n"}) {
		bundle := check_text("input.odin", text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), EXIT_CLEAN)
		check_free(&bundle)
	}
}

@(test)
single_file_package_checks_dynamic_parameter_prefixes_without_proving_skipped_types :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nf :: proc(#no_alias p: [dynamic]int) {}\nmain :: proc() {}\n", "'#no_alias' can only be applied to pointer-like type parameters"},
		{"package main\nf :: proc(#no_capture p: [dynamic][dynamic]bool) {}\nmain :: proc() {}\n", "'#no_capture' can only be applied to pointer-like types"},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		testing.expect_value(t, bundle.finding_count, 1)
		if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, item.message)}
		check_free(&bundle)
	}
	bundle := check_text("input.odin", "package main\nf :: proc(#by_ptr p: [dynamic]int) {}\nmain :: proc() {}\n", context.allocator, ".odin")
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "package")
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
}

@(test)
single_file_package_rejects_unproven_entry_and_import :: proc(t: ^testing.T) {
	for text in ([?]string{"package main\nx :: 1\n", "package main\nmain :: proc(x: int) {}\n", "package main\nimport \"core:fmt\"\nmain :: proc() {}\n", "#+build ignore\npackage main\nmain :: proc() {}\n"}) {
		bundle := check_text("input.odin", text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "package")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		check_free(&bundle)
	}
}

@(test)
single_file_package_reports_complete_grammar_errors_before_semantic_proof :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { #unroll for i in 0..<3 do\n_=i }\n", "Syntax Error: The body of a 'do' must be on the same line as the for statement"},
		{"package main\nf :: proc() {}\nmain :: proc() { #unroll for i in 0..<2 do { _ = i } }\n", "Syntax Error: Expected a normal statement rather than a block statement"},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		testing.expect_value(t, bundle.finding_count, 1)
		if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, item.message)}
		check_free(&bundle)
	}
}

@(test)
package_grammar_errors_do_not_bypass_file_selection :: proc(t: ^testing.T) {
	text := "package main\nmain :: proc() { #unroll for i in 0..<3 do\n_=i }\n"
	for item in ([?]struct {path, source: string}{
		{"input_linux.odin", text},
		{".hidden.odin", text},
		{"input.odin", "#+build ignore\npackage main\nmain :: proc() { #unroll for i in 0..<3 do\n_=i }\n"},
		{"input.odin", "package main\nimport \"core:fmt\"\nmain :: proc() { #unroll for i in 0..<3 do\n_=i }\n"},
	}) {
		bundle := check_text(item.path, item.source, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "package")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		check_free(&bundle)
	}
}

@(test)
package_grammar_only_does_not_hide_unrendered_errors :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package main\nx :: \"\\U00110000\"\n",
		"package main\nx :: \"\\U00110000\"\nmain :: proc() { #unroll for i in 0..<3 do\n_=i }\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "package")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		check_free(&bundle)
	}
}

@(test)
single_file_package_rejects_unchecked_declarations :: proc(t: ^testing.T) {
	text := "package main\nvalue :: #config(UNSPECIFIED, 1)\nmain :: proc() {}\n"
	bundle := check_text("input.odin", text, context.allocator, ".odin")
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "package")
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
}

@(test)
incomplete_check_keeps_existing_source_errors :: proc(t: ^testing.T) {
	text := "package main\nf :: proc(p: ^(1/0)) {}\nmain :: proc() {}\n"
	bundle := check_text("input.odin", text, context.allocator, ".odin")
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.complete, false)
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
	testing.expect_value(t, bundle.finding_count, 1)
	if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, "Division by zero not allowed")}
}

@(test)
single_file_package_rejects_compile_time_directives :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package main\nmain :: proc() { #assert(false, \"x\" + \"y\") }\n",
		"package main\nmain :: proc() { #assert(true, \"x\\n\") }\n",
		"package main\nmain :: proc() { #assert(false, \"☃\") }\n",
		"package main\nmain :: proc() { #assert(false /* ☃ */) }\n",
		"package main\nmain :: proc() { #assert(1i) }\n",
		"package main\nmain :: proc() { #assert(1e2) }\n",
		"package main\nmain :: proc() { #assert(1e999) }\n",
		"package main\nmain :: proc() { #assert(B, \"x\"); B :: false }\n",
		"package main\nmain :: proc() { #assert(\"x\\n\") }\n",
		"package main\nf :: proc() {}\nmain :: proc() { #assert(true) }\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "package")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		check_free(&bundle)
	}
}

@(test)
single_file_package_checks_invalid_assertion_forms :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nmain :: proc() { #assert(1, missing) }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1, 42) }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(1, 'a') }\n", "'1' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(0x10) }\n", "'0x10' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(nil) }\n", "'nil' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert(\"hello\") }\n", "'\"hello\"' is not a constant boolean"},
		{"package main\nmain :: proc() { #assert() }\n", "'#assert' expects either 1 or 2 arguments, got 0"},
		{"package main\nmain :: proc() { #assert(condition = true) }\n", "'field = value' calling is not allowed on built-in procedures"},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		testing.expect_value(t, bundle.finding_count, 1)
		if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, item.message)}
		check_free(&bundle)
	}
}

@(test)
single_file_package_checks_literal_assertion_messages :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, exit: int}{
		{"package main\nmain :: proc() { #assert(true, \"ok\") }\n", "", EXIT_CLEAN},
		{"package main\nmain :: proc() { #assert(false, \"broken\") }\n", "Compile time assertion: false (\"broken\")", EXIT_FAILURE},
		{"package main\nmain :: proc() { #assert(false, `broken`) }\n", "Compile time assertion: false (`broken`)", EXIT_FAILURE},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), item.exit)
		if item.message != "" {
			testing.expect_value(t, bundle.finding_count, 1)
			if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, item.message)}
		}
		check_free(&bundle)
	}
}

@(test)
single_file_package_checks_local_boolean_assertions :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, exit: int}{
		{"package main\nmain :: proc() { #assert(B); B :: false }\n", "Compile time assertion: B", EXIT_FAILURE},
		{"package main\nmain :: proc() { B :: false; #assert(B) }\n", "Compile time assertion: B", EXIT_FAILURE},
		{"package main\nmain :: proc() { #assert(assert); assert :: false }\n", "Compile time assertion: assert", EXIT_FAILURE},
		{"package main\nmain :: proc() { #assert(B); B :: true }\n", "", EXIT_CLEAN},
		{"package main\nmain :: proc() { B :: true; #assert(B) }\n", "", EXIT_CLEAN},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), item.exit)
		if item.message != "" {
			testing.expect_value(t, bundle.finding_count, 1)
			if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, item.message)}
		}
		check_free(&bundle)
	}
}

@(test)
single_file_package_checks_parameter_prefix :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, exit: int}{
		{"package main\nf :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", "'#no_alias' can only be applied to pointer-like type parameters", EXIT_FAILURE},
		{"package main\nf :: proc(#no_alias arg: int) {}\nmain :: proc() {}\n", "'#no_alias' can only be applied to pointer-like type parameters", EXIT_FAILURE},
		{"package main\nmain :: proc() {}\nf :: proc(#no_alias p: rawptr) {}\n", "", EXIT_CLEAN},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), item.exit)
		if item.message != "" {
			testing.expect_value(t, bundle.finding_count, 1)
			if bundle.finding_count == 1 {testing.expect_value(t, bundle.messages[0].message, item.message)}
		}
		check_free(&bundle)
	}
}

@(test)
file_checks_shadowed_boolean_assertion_message_boundary :: proc(t: ^testing.T) {
	text: [1200]u8
	at := copy(text[:], "package main\nmain :: proc() { true :: false; #assert(true, \"")
	for i in 0..<1022 {text[at + i] = 'x'}
	at += 1022
	at += copy(text[at:], "\") }\n")
	bundle := check_text("input.odin", string(text[:at]), context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	if bundle.finding_count == 1 {
		message := bundle.messages[0].message
		prefix := "Compile time assertion: true (\""
		testing.expect_value(t, len(message), len(prefix) + 1022 + 2)
		if len(message) >= len(prefix) + 2 {
			testing.expect_value(t, message[:len(prefix)], prefix)
			testing.expect_value(t, message[len(message) - 2:], "\")")
		}
	}
}

@(test)
single_file_package_checks_literal_assertions :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, exit, count: int}{
		{"package main\nmain :: proc() { #assert(true) }\n", EXIT_CLEAN, 0},
		{"package main\nmain :: proc() { #assert(false) }\n", EXIT_FAILURE, 1},
		{"package main\nmain :: proc() { #assert(true); #assert(false) }\n", EXIT_FAILURE, 1},
	}
	for item in cases {
		bundle := check_text("input.odin", item.text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "")
		testing.expect_value(t, exit_for(&bundle), item.exit)
		testing.expect_value(t, bundle.finding_count, item.count)
		if bundle.finding_count == 1 {
			testing.expect_value(t, bundle.messages[0].message, "Compile time assertion: false")
		}
		check_free(&bundle)
	}
}

@(test)
single_file_package_rejects_unproven_type_and_binding_forms :: proc(t: ^testing.T) {
	for text in ([?]string{
		"package main\nS :: bit_set[-3..=3; u8]\nmain :: proc() {}\n",
		"package main\nf :: proc(x: $T) {}\nmain :: proc() {}\n",
		"package main\nf :: proc(using x: int) {}\nmain :: proc() {}\n",
	}) {
		bundle := check_text("input.odin", text, context.allocator, ".odin")
		testing.expect_value(t, bundle.tool_failure, "package")
		testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
		check_free(&bundle)
	}
}

@(test)
single_file_flag_can_precede_or_follow_json_flag :: proc(t: ^testing.T) {
	for args in ([?][]string{
		{"thor", "check", "input", "-file", "-json-errors"},
		{"thor", "check", "input", "-json-errors", "-file"},
	}) {
		parsed, err := parse_arguments(args)
		testing.expect_value(t, err, Argument_Error.None)
		testing.expect(t, parsed.file_mode && parsed.json_errors)
	}
	_, duplicate := parse_arguments([]string{"thor", "check", "input", "-file", "-file"})
	testing.expect_value(t, duplicate, Argument_Error.Extra_Arguments)
}
