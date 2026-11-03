package thor

import "core:testing"

@(test)
parse_newline_caret_stays_at_visible_line_end :: proc(t: ^testing.T) {
	bundle := check_text("input.odin", "package main\r\nf :: proc() { for x in ..<4 {}   \r\n}\r\n", context.allocator)
	defer check_free(&bundle)
	output, ok := render_findings(&bundle, context.allocator)
	defer if output != nil {delete(output, context.allocator)}
	testing.expect(t, ok)
	expected := "input.odin(2:24) Syntax Error: Expected an operand \n\tf :: proc() { for x in ..<4 {} \n\t                       ^ \n" +
	            "input.odin(2:35) Syntax Error: Expected '{', got 'newline' \n\tf :: proc() { for x in ..<4 {} \n\t                              ^ \n" +
	            "input.odin(4:0) Syntax Error: Expected '}', got 'EOF' \n\t( empty line ) \n"
	testing.expect_value(t, string(output), expected)
}

@(test)
thread_count_flags_follow_reference_integer_validation :: proc(t: ^testing.T) {
	Example :: struct {value: string, valid, positive: bool}
	examples := [?]Example{
		{"1", true, true}, {"0001", true, true}, {"0", true, false},
		{"-01", true, false}, {"0x1", true, true}, {"0b10", true, true},
		{"0o10", true, true}, {"0zA", true, true}, {"1_0", true, true},
		{"1e+1", true, true}, {"0e1", true, false},
		{"1e512", true, false}, {"1e513", false, false},
		{"18446744073709551616", true, false}, {"18446744073709551617", true, true},
		{"9223372036854775808", true, false}, {"-9223372036854775809", true, true},
		{"0xffffffffffffffff", true, false}, {"1e18446744073709551616", true, true},
		{"abc", false, false}, {"1.0", false, false}, {"+1", false, false},
		{"-0x1", false, false}, {"0x_", false, false}, {"1e-1", false, false},
	}
	for example in examples {
		valid, positive := thread_integer(example.value)
		testing.expect(t, valid == example.valid && (!valid || positive == example.positive), example.value)
	}
	parsed, error := parse_arguments([]string{"thor", "check", "input", "--thread-count:0"})
	testing.expect_value(t, error, Argument_Error.None)
	testing.expect(t, parsed.thread_seen && parsed.thread_warning)
	_, missing := parse_arguments([]string{"thor", "check", "input", "-thread-count"})
	testing.expect_value(t, missing, Argument_Error.Thread_Missing)
	_, duplicate := parse_arguments([]string{"thor", "check", "input", "-thread-count:1", "-thread-count:2"})
	testing.expect_value(t, duplicate, Argument_Error.Thread_Duplicate)
	_, underscore := parse_arguments([]string{"thor", "check", "input", "-collection:_=."})
	testing.expect_value(t, underscore, Argument_Error.Collection_Underscore)
}

@(test)
arguments_require_check_and_path :: proc(t: ^testing.T) {
	_, missing_command := parse_arguments([]string{"thor"})
	testing.expect_value(t, missing_command, Argument_Error.Missing_Command)
	_, unknown_command := parse_arguments([]string{"thor", "build"})
	testing.expect_value(t, unknown_command, Argument_Error.Unknown_Command)
	_, missing_path := parse_arguments([]string{"thor", "check"})
	testing.expect_value(t, missing_path, Argument_Error.Missing_Path)
	_, extra_arguments := parse_arguments([]string{"thor", "check", "a.odin", "b.odin"})
	testing.expect_value(t, extra_arguments, Argument_Error.Extra_Arguments)
	parsed, no_error := parse_arguments([]string{"thor", "check", "main.odin"})
	testing.expect_value(t, no_error, Argument_Error.None)
	testing.expect_value(t, parsed.command, "check")
	testing.expect_value(t, parsed.path, "main.odin")
	testing.expect_value(t, parsed.json_errors, false)
	flagged, flag_error := parse_arguments([]string{"thor", "check", "main.odin", "--json-errors"})
	testing.expect_value(t, flag_error, Argument_Error.None)
	testing.expect_value(t, flagged.json_errors, true)
	dashed, dash_error := parse_arguments([]string{"thor", "check", "main.odin", "-json-errors"})
	testing.expect_value(t, dash_error, Argument_Error.None)
	testing.expect_value(t, dashed.json_errors, true)
	_, misplaced := parse_arguments([]string{"thor", "check", "main.odin", "--json-errors", "extra"})
	testing.expect_value(t, misplaced, Argument_Error.Extra_Arguments)
	_, unknown_flag := parse_arguments([]string{"thor", "check", "main.odin", "--text"})
	testing.expect_value(t, unknown_flag, Argument_Error.Extra_Arguments)
}

@(test)
arguments_accept_version :: proc(t: ^testing.T) {
	parsed, no_error := parse_arguments([]string{"thor", "version"})
	testing.expect_value(t, no_error, Argument_Error.None)
	testing.expect_value(t, parsed.command, "version")
	testing.expect_value(t, parsed.path, "")
	testing.expect_value(t, parsed.json_errors, false)
	_, extra_arguments := parse_arguments([]string{"thor", "version", "extra"})
	testing.expect_value(t, extra_arguments, Argument_Error.Extra_Arguments)
	_, version_flag := parse_arguments([]string{"thor", "version", "--json-errors"})
	testing.expect_value(t, version_flag, Argument_Error.Extra_Arguments)
}

@(test)
host_build_words_stay_in_vocabulary :: proc(t: ^testing.T) {
	operating_system, architecture := host_build_words()
	if len(operating_system) > 0 {
		known := false
		for word in ([?]string{"windows", "darwin", "linux", "freebsd", "openbsd", "netbsd", "wasi", "js", "orca", "freestanding"}) {
			if operating_system == word {
				known = true
			}
		}
		testing.expect(t, known)
	}
	if len(architecture) > 0 {
		known := false
		for word in ([?]string{"amd64", "i386", "arm32", "arm64", "wasm32", "wasm64p32", "riscv64"}) {
			if architecture == word {
				known = true
			}
		}
		testing.expect(t, known)
	}
}

@(test)
clean_source_checks_without_findings :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc() {\n}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 0)
	testing.expect_value(t, bundle.has_errors, false)
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_CLEAN)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect_value(t, len(rendered), 0)
}

@(test)
broken_source_reports_findings :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nbad :: ;\ngood :: 1\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect(t, bundle.finding_count > 0)
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect(t, len(rendered) > 0)
}

@(test)
lexical_findings_survive_with_content :: proc(t: ^testing.T) {
	head := "package main\n"
	tail := "\nmain :: proc() {\n}\n"
	buffer := make([]u8, len(head)+3+len(tail), context.allocator)
	defer delete(buffer, context.allocator)
	copy(buffer, head)
	buffer[len(head)] = 0xef
	buffer[len(head)+1] = 0xbb
	buffer[len(head)+2] = 0xbf
	copy(buffer[len(head)+3:], tail)
	bundle := check_text("main.odin", string(buffer), context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 2)
	testing.expect_value(t, bundle.messages[0].code, "LEX003")
	testing.expect_value(t, bundle.has_errors, true)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect(t, len(rendered) > 0)
}

@(test)
json_stream_matches_reference_shape :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nbad :: ;\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	encoded, encode_ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil {
		delete(encoded, context.allocator)
	}
	testing.expect_value(t, encode_ok, true)
	expected := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 20,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 8,\n\t\t\t\t\"end_column\": 8\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Syntax Error: Expected an operand\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(encoded), expected)
}

@(test)
json_multiline_span_uses_start_column :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nx: Missing = (\nint\n)\nmain :: proc() {}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 2)
	encoded, encode_ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil { delete(encoded, context.allocator) }
	testing.expect_value(t, encode_ok, true)
	expected := "{\n\t\"error_count\": 2,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 16,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 4,\n\t\t\t\t\"end_column\": 11\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Undeclared name: Missing\"\n\t\t\t]\n\t\t},\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 26,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 14,\n\t\t\t\t\"end_column\": 14\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"'(int)' is not an expression but a type, in this context it is ambiguous\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(encoded), expected)
}

@(test)
json_stream_is_empty_when_clean :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc() {\n}\n", context.allocator)
	defer check_free(&bundle)
	encoded, encode_ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil {
		delete(encoded, context.allocator)
	}
	testing.expect_value(t, encode_ok, true)
	testing.expect_value(t, len(encoded), 0)
}

@(test)
json_string_escapes_delimiters_and_controls :: proc(t: ^testing.T) {
	buffer := Json_Buffer{allocator = context.allocator}
	defer if buffer.data != nil {
		delete(buffer.data, context.allocator)
	}
	json_string(&buffer, "say \"hi\" \\ bye\nnext\tcell\x01end", false)
	testing.expect_value(t, string(buffer.data[:buffer.length]), "\"say \\\"hi\\\" \\\\ bye\\nnext\\tcell\\u0001end\"")
	slashed := Json_Buffer{allocator = context.allocator}
	defer if slashed.data != nil {
		delete(slashed.data, context.allocator)
	}
	json_string(&slashed, "C:\\tmp\\x.odin", true)
	testing.expect_value(t, string(slashed.data[:slashed.length]), "\"C:/tmp/x.odin\"")
}

@(test)
json_primary_messages_follow_reference_line_splitting :: proc(t: ^testing.T) {
	cases := [?]struct {text, encoded: string, stopped: bool}{
		{"first\nsecond", "\"first\",\n\t\t\t\t\"second\"", false},
		{"first\n\nthird", "\"first\"", true},
		{"first \t\r\nsecond\x00", "\"first\",\n\t\t\t\t\"second\"", false},
		{"first\n", "\"first\"", true},
	}
	for item in cases {
		buffer := Json_Buffer{allocator = context.allocator}
		stopped := json_primary_lines(&buffer, item.text)
		testing.expect_value(t, stopped, item.stopped)
		testing.expect_value(t, string(buffer.data[:buffer.length]), item.encoded)
		if buffer.data != nil {delete(buffer.data, context.allocator)}
	}
}

@(test)
body_findings_survive_discharge :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc() {\nx := ;\n}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	testing.expect_value(t, bundle.has_errors, true)
	rendered, render_ok := render_findings(&bundle, context.allocator)
	defer if rendered != nil {
		delete(rendered, context.allocator)
	}
	testing.expect_value(t, render_ok, true)
	testing.expect(t, len(rendered) > 0)
}

@(test)
declared_values_check_through_command :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nx := 1\ny := x + 2\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 0)
	testing.expect_value(t, bundle.has_errors, false)
	testing.expect_value(t, bundle.complete, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_CLEAN)
}

@(test)
declared_mismatch_reports_through_command :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nx : int = \"s\"\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	testing.expect_value(t, bundle.messages[0].code, "SEM016")
	testing.expect_value(t, bundle.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, bundle.has_errors, true)
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
}

@(test)
duplicate_names_report_through_command :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nx := 1\nx := 2\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	testing.expect_value(t, bundle.messages[0].code, "SEM001")
	testing.expect_value(t, bundle.messages[0].message, "Redeclaration of 'x' in this scope")
	testing.expect(t, len(bundle.messages[0].labels) == 1, "redeclaration names its previous declaration")
	testing.expect_value(t, exit_for(&bundle), EXIT_FAILURE)
}

@(test)
reduplicate_label_json_matches_reference_shape :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nx := 1\nx := 2\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	encoded, encode_ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil {
		delete(encoded, context.allocator)
	}
	testing.expect_value(t, encode_ok, true)
	expected := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 20,\n\t\t\t\t\"line\": 3,\n\t\t\t\t\"column\": 1,\n\t\t\t\t\"end_column\": 1\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Redeclaration of 'x' in this scope\",\n\t\t\t\t\"\\tat main.odin(2:1)\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(encoded), expected)
}

@(test)
labeled_finding_json_leads_with_text :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nmain :: proc() {\n\tx: u8 = 1;\n\tswitch x {\n\tcase 1:\n\t\t_ = x;\n\tcase 1:\n\t\t_ = x;\n\t}\n}\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	encoded, encode_ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil {
		delete(encoded, context.allocator)
	}
	testing.expect_value(t, encode_ok, true)
	expected := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 78,\n\t\t\t\t\"line\": 7,\n\t\t\t\t\"column\": 7,\n\t\t\t\t\"end_column\": 8\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Duplicate case '1'\",\n\t\t\t\t\"\\tprevious case at main.odin(5:7)\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(encoded), expected)
}

@(test)
declaration_json_matches_reference_shape :: proc(t: ^testing.T) {
	bundle := check_text("main.odin", "package main\nx : int = \"s\"\n", context.allocator)
	defer check_free(&bundle)
	testing.expect_value(t, bundle.tool_failure, "")
	testing.expect_value(t, bundle.finding_count, 1)
	encoded, encode_ok := encode_json_errors(&bundle, context.allocator)
	defer if encoded != nil {
		delete(encoded, context.allocator)
	}
	testing.expect_value(t, encode_ok, true)
	expected := "{\n\t\"error_count\": 1,\n\t\"errors\": [\n\t\t{\n\t\t\t\"type\": \"error\",\n\t\t\t\"pos\": {\n\t\t\t\t\"file\": \"main.odin\",\n\t\t\t\t\"offset\": 23,\n\t\t\t\t\"line\": 2,\n\t\t\t\t\"column\": 11,\n\t\t\t\t\"end_column\": 14\n\t\t\t},\n\t\t\t\"msgs\": [\n\t\t\t\t\"Cannot convert '\\\"s\\\"' to 'int' from 'untyped string', got \\\"s\\\"\"\n\t\t\t]\n\t\t}\n\t]\n}\n"
	testing.expect_value(t, string(encoded), expected)
}
