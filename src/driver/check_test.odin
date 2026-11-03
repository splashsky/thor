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
	// Wide member lists (sixty-five enum members run past
	// one hundred fifty tokens) need headroom here.
	raw:      [256]lexer.Token,
	input:    [256]parser.Input_Token,
	outline:  [512]syntax.Node,
	scratch:  [512]syntax.Token_Index,
	probe:    [128]diagnostic.Message,
}

// Returns parse findings directly, or checks a syntax-clean file.
@(private="package")
check_parse_findings :: proc(c: ^check_case, result: parser.File_Result) -> Check_Result {
	used := 0
	for message, i in c.probe[:result.diagnostic_count] {
		c.messages[i] = message
		size := len(message.message)
		if size > len(c.pool) - used {return {error = .Capacity}}
		copy(c.pool[used:], message.message)
		c.messages[i].message = string(c.pool[used:used + size])
		used += size
		for note, j in message.notes {
			if len(note) > len(c.pool) - used {return {error = .Capacity}}
			copy(c.pool[used:], note)
			message.notes[j] = string(c.pool[used:used + len(note)])
			used += len(note)
		}
	}
	return {diagnostics = result.diagnostic_count}
}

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
	result := check_unit(snapshot, c.input[:normalized.token_count], c.raw[:lexical.token_count], c.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, c.nodes[:], c.digits[:], c.strings[:], c.messages[:], c.labels[:], c.notes[:], c.pool[:], parsed)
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
earlier_parameters_shadow_type_names_in_later_types :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nf :: proc(int: bool, a: [2]int) {}\nmain :: proc() {}\n", "'int' used as a type when not a type"},
		{"package main\nf :: proc(int: bool, a: ^int) {}\nmain :: proc() {}\n", "'int' used as a type when not a type"},
		{"package main\nT :: int\nf :: proc(T: bool, a: []T) {}\nmain :: proc() {}\n", "'T' used as a type when not a type"},
		{"package main\nf :: proc(Missing: bool, a: Missing) {}\nmain :: proc() {}\n", "'Missing' used as a type when not a type"},
		{"package main\nf :: proc(int: int) {}\nmain :: proc() {}\n", ""},
		{"package main\nf :: proc(a: [2]int, int: bool) {}\nmain :: proc() {}\n", ""},
		{"package main\nf :: proc(int, a: int) {}\nmain :: proc() {}\n", ""},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 0 if item.message == "" else 1
		if testing.expect_value(t, result.diagnostics, count) && count == 1 {
			testing.expect_value(t, c.messages[0].message, item.message)
		}
	}
}

@(test)
file_library_aliases_are_used_lazily :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nforeign import libc \"system:c\"\na :: libc\nmain :: proc() {}\n", ""},
		{"package main\nforeign import libc \"system:c\"\na :: libc\nmain :: proc() { _ = a }\n", "Use of library 'a' not in foreign block"},
		{"package main\nforeign import libc \"system:c\"\na :: b\nb :: libc\nforeign a { x: int }\nmain :: proc() { _ = x }\n", ""},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 0 if item.message == "" else 1
		if testing.expect_value(t, result.diagnostics, count) && count == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}

@(test)
foreign_library_value_uses_respect_local_shadowing :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nforeign import libc \"system:c\"\nmain :: proc() { _ = libc }\n", "Use of library 'libc' not in foreign block"},
		{"package main\nforeign import libc \"system:c\"\nx: libc\nmain :: proc() {}\n", "Use of library 'libc' not in foreign block"},
		{"package main\nforeign import libc \"system:c\"\nmain :: proc() { libc := 1; _ = libc }\n", ""},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 0 if item.message == "" else 1
		if testing.expect_value(t, result.diagnostics, count) && count == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}

@(test)
foreign_header_checking_preserves_declaration_counts :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string}{
		{"package main\nforeign libc { x: int }\nforeign import libc \"system:c\"\nmain :: proc() { _ = x }\n", ""},
		{"package main\nforeign missing { x: int }\nmain :: proc() { _ = x }\n", "Undeclared name: missing"},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.declarations, 2)
		testing.expect_value(t, result.checked, 2)
		count := 0 if item.message == "" else 1
		if testing.expect_value(t, result.diagnostics, count) && count == 1 {testing.expect_value(t, c.messages[0].message, item.message)}
	}
}

@(test)
local_foreign_variables_use_body_attribute_policy :: proc(t: ^testing.T) {
	cases := [?]struct {text, message: string, start, end: u64}{
		{"package main\nmain :: proc() { foreign { @(link_name = \"x\") x: int } }\n", "Only a variable at file scope can have a 'link_name'", 42, 57},
		{"package main\nmain :: proc() { foreign { @(thread_local) x: int } }\n", "A foreign block variable cannot be thread local", 42, 54},
		{"package main\nmain :: proc() { foreign { @(private) x: int } }\n", "Attribute 'private' is not allowed on a non file scope entity", 51, 57},
		{"package main\nmain :: proc() { foreign { @(static) x: int } }\n", "", 0, 0},
	}
	for item in cases {
		c: check_case
		result, ok := check_source(t, &c, item.text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		count := 0 if item.message == "" else 1
		if testing.expect_value(t, result.diagnostics, count) && count == 1 {
			testing.expect_value(t, c.messages[0].message, item.message)
			testing.expect_value(t, c.messages[0].primary.start, item.start)
			testing.expect_value(t, c.messages[0].primary.end, item.end)
		}
	}
}

@(test)
dynamic_missing_recovery_checks_body :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: [dynamic]Missing) { _ = bad }\nmain :: proc() {}\n")
	if !ok { return }
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: Missing")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: bad")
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
binary_mixed_string_poisons :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmix_a :: proc(a: i32) -> i32 {\nreturn a\n}\nmain :: proc() {\na := mix_a(3)\nb := a + \"s\"\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'i32' from 'untyped string', got \"s\"")
}

@(test)
body_binary_untyped_left_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = 1 + \"s\";\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'untyped string' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(36))
}

@(test)
body_binary_typed_goal_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: string : \"a\";\nmain :: proc() {\n\t_ = s + 7;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '7' to 'string' from 'untyped integer', got 7")
	testing.expect_value(t, c.messages[0].primary.start, u64(56))
	testing.expect_value(t, c.messages[0].primary.end, u64(57))
}

@(test)
body_binary_int_overflow_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx: u8 = 1;\n\t_ = x + 300;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert numeric value '300' from '300' to 'u8' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, c.messages[0].primary.start, u64(51))
	testing.expect_value(t, c.messages[0].primary.end, u64(54))
}

@(test)
body_binary_fraction_truncates_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx: i8 = 1;\n\t_ = x + 1.5;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "'1.5' truncated to 'i8', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(51))
	testing.expect_value(t, c.messages[0].primary.end, u64(54))
}

@(test)
body_compare_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: string : \"a\";\nmain :: proc() {\n\tx: int = 1;\n\t_ = s == x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'string' and 'int'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(65))
	testing.expect_value(t, c.messages[0].primary.end, u64(71))
}

@(test)
body_compare_unordered_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tb, c: bool;\n\t_ = b < c;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'bool' and 'bool'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, u64(53))
}

@(test)
body_compare_nil_both_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = nil == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}

@(test)
body_compare_nilable_equality_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string};\nmain :: proc() {\n\tp: ^int = nil;\n\ts: []int = nil;\n\tm: map[string]int = nil;\n\tE :: enum {A, B};\n\te: E = .A;\n\tc: Value = nil;\n\t_ = p == nil;\n\t_ = nil != s;\n\t_ = m == nil;\n\t_ = e != nil;\n\t_ = c == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_compare_nil_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ti := 3;\n\t_ = i == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, c.messages[0].primary.end, u64(52))
}

@(test)
body_compare_nil_convert_left_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ti := 3;\n\t_ = nil == i;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, c.messages[0].primary.end, u64(47))
}

@(test)
body_compare_nil_ordered_names_nil_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int = nil;\n\t_ = p < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(51))
	testing.expect_value(t, c.messages[0].primary.end, u64(58))
}

@(test)
body_compare_nil_ordered_names_goal_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: []int = nil;\n\t_ = s < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type '[]int' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(52))
	testing.expect_value(t, c.messages[0].primary.end, u64(59))
}

@(test)
body_compare_nil_ordered_map_names_goal_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tm: map[string]int = nil;\n\t_ = m >= nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'map[string]int' is not simply comparable, so operator '>=' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(61))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
body_compare_nil_ordered_nil_left_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: []int = nil;\n\t_ = nil < s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(52))
	testing.expect_value(t, c.messages[0].primary.end, u64(59))
}

@(test)
body_compare_nil_ordered_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ti := 3;\n\t_ = i < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, u64(51))
}

@(test)
body_compare_nil_ordered_enum_union_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tE :: enum {A, B};\n\te: E = .A;\n\t_ = e < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(66))
	testing.expect_value(t, c.messages[0].primary.end, u64(73))
}

@(test)
body_compare_ptr_ordered_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp, q: ^int = nil, nil;\n\t_ = p < q;\n\t_ = q >= p;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_compare_slice_equality_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ta, b: []int = nil, nil;\n\t_ = a == b;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type '[]int' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(66))
}

@(test)
body_compare_struct_ordered_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct{x: int};\nmain :: proc() {\n\ta, b: S = {}, {};\n\t_ = a < b;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'S' and 'S'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(75))
	testing.expect_value(t, c.messages[0].primary.end, u64(80))
}

@(test)
body_compare_union_ordered_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string};\nmain :: proc() {\n\tc, d: Value = nil, nil;\n\t_ = c < d;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'Value' and 'Value'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(90))
	testing.expect_value(t, c.messages[0].primary.end, u64(95))
}

@(test)
body_compare_distinct_ordered_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nI :: distinct int;\nmain :: proc() {\n\ta, b: I = 1, 2;\n\t_ = a < b;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_proc_type_alias_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tP :: proc(x: int);\n\tp: P = nil;\n\t_ = p == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_proc_type_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tP :: proc(x: int);\n\tp: P = nil;\n\t_ = p == 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'P' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(73))
	testing.expect_value(t, c.messages[0].primary.end, u64(74))
}

@(test)
body_proc_var_call_truncation_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tP :: proc(x: int);\n\tp: P = nil;\n\tp(1.5);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "'1.5' truncated to 'int', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(66))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
body_proc_same_signature_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ng :: proc(x: int) {}\nh :: proc(x: int) {}\nmain :: proc() {\n\t_ = g == h;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_proc_convention_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nP :: proc \"c\" (x: int);\nQ :: proc(x: int);\nmain :: proc() {\n\tp: P = nil;\n\tq: Q = nil;\n\t_ = p == q;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'P' and 'Q'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(104))
	testing.expect_value(t, c.messages[0].primary.end, u64(110))
}

@(test)
body_bit_set_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nd: S\nmain :: proc() {\n\t_ = b == 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'bit_set[E]' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(85))
	testing.expect_value(t, c.messages[0].primary.end, u64(86))
}

@(test)
body_bit_set_backing_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E; u16]\nb: S\nmain :: proc() {\n\t_ = b == 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'bit_set[E; u16]' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(85))
	testing.expect_value(t, c.messages[0].primary.end, u64(86))
}

@(test)
body_bit_set_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nF :: enum { X, Y }\nS :: bit_set[E]\nT :: bit_set[F]\nb: S\nt: T\nmain :: proc() {\n\t_ = b == t;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'bit_set[E]' and 'bit_set[F]'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(115))
	testing.expect_value(t, c.messages[0].primary.end, u64(121))
}

@(test)
body_bit_set_same_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nd: S\nmain :: proc() {\n\t_ = b == d;\n\t_ = b < d;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_bit_set_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nmain :: proc() {\n\t_ = b == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_nil_add_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ni: int\nmain :: proc() {\n\t_ = i + nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'int' from 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(46))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
}

@(test)
body_nil_add_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np: ^int\nmain :: proc() {\n\t_ = p + nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'p + nil' : '^int' vs 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(45))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}

@(test)
body_nil_both_numeric_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = nil + nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '+' is only allowed with numeric expressions")
	testing.expect_value(t, c.messages[0].primary.start, u64(39))
	testing.expect_value(t, c.messages[0].primary.end, u64(39))
}

@(test)
body_nil_shift_count_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ni: int\nmain :: proc() {\n\t_ = i << nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value 'nil' to 'untyped integer' from 'untyped nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(50))
}

@(test)
body_nil_shift_base_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ni: int\nmain :: proc() {\n\t_ = nil << i;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shift amount 'i' must be an unsigned integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, c.messages[0].primary.end, u64(50))
}

@(test)
body_nil_neg_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = -nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Operator '-' is not allowed with 'nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(35))
}

@(test)
body_nil_address_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = &nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot take the pointer address of 'nil'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(35))
}

@(test)
body_nil_not_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = !nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(35))
}

@(test)
body_nil_complement_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = ~nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Operator '~' is only allowed with integers, booleans, or bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(35))
}

@(test)
body_compare_nil_ordered_union_names_nil_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nValue :: union {int, string};\nmain :: proc() {\n\tc: Value = nil;\n\t_ = c < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(82))
	testing.expect_value(t, c.messages[0].primary.end, u64(89))
}

@(test)
body_binary_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: string : \"a\";\nmain :: proc() {\n\tx: int = 1;\n\t_ = s % x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 's % x' : 'string' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(67))
	testing.expect_value(t, c.messages[0].primary.end, u64(67))
}

@(test)
body_not_integer_suggests_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx: int = 5;\n\t_ = !x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '!' is only allowed on boolean expressions")
	testing.expect_value(t, len(c.messages[0].notes), 3)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean to do one of the following?")
	testing.expect_value(t, c.messages[0].notes[1], "\t\t'x == 0'?")
	testing.expect_value(t, c.messages[0].notes[2], "\t\tUse of the bitwise not operator '~'?")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, u64(50))
}

@(test)
body_aggregate_goal_names_nominal_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct { x: int }\nmain :: proc() {\n\ts: S;\n\t_ = s + 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(69))
	testing.expect_value(t, c.messages[0].primary.end, u64(70))
	compare: check_case
	compare_result, compare_ok := check_source(t, &compare, "package main\nS :: struct { x: int }\nmain :: proc() {\n\ts: S;\n\tb: bool;\n\t_ = s == b;\n}\n")
	if !compare_ok {
		return
	}
	testing.expect_value(t, compare_result.error, Check_Error.None)
	testing.expect_value(t, compare_result.diagnostics, 1)
	testing.expect_value(t, compare.messages[0].code, "SEM009")
	testing.expect_value(t, compare.messages[0].message, "Cannot compare expression. Mismatched types 'S' and 'bool'.")
	testing.expect_value(t, compare.messages[0].primary.start, u64(75))
	testing.expect_value(t, compare.messages[0].primary.end, u64(81))
}

@(test)
body_declare_negative_unsigned_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx: u8 = -1;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert numeric value '-1' from '-1' to 'u8' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].notes[0], "\tA negative value cannot be represented by the unsigned integer type 'u8'")
	testing.expect_value(t, c.messages[0].notes[1], "\tSuggestion: ~u8(0)")
	testing.expect_value(t, c.messages[0].primary.start, u64(39))
	testing.expect_value(t, c.messages[0].primary.end, u64(41))
}

@(test)
body_switch_case_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nK : int : 5;\nmain :: proc() {\n\ts: string;\n\tswitch s {\n\tcase K:\n\t\t_ = s;\n\t}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'int' and 'string'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(73))
	testing.expect_value(t, c.messages[0].primary.end, u64(74))
}

@(test)
body_duplicate_params_report_once :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(x, x: int) {\n\t_ = x;\n}\nmain :: proc() {\n\tfoo(1, 2);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'x' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(28))
	testing.expect_value(t, c.messages[0].primary.end, u64(28))
}

@(test)
unary_string_operand_names_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nb := -\"s\"\n_ = b\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Operator '-' is not allowed with '\"s\"'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(35))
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
call_undeclared_callee_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx := foo()\n")
	if !ok {
		return
	}
	// A callee nothing declares can never resolve on a later pass,
	// so it reports through the ordinary use entry instead of
	// stalling silently, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: foo")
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
checking_policy_nested_enable_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#no_bounds_check {\na := [3]int{1, 2, 3}\n#bounds_check {\n_ = a[5]\n}\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '5' is out of bounds range 0..<3, got 5")
}

@(test)
checking_policy_nested_disable_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#bounds_check {\na := [3]int{1, 2, 3}\n#no_bounds_check {\n_ = a[5]\n}\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
checking_policy_sibling_keeps_policy :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#no_bounds_check {\na := [3]int{1, 2, 3}\n_ = a[5]\n}\nb := [3]int{1, 2, 3}\n_ = b[5]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '5' is out of bounds range 0..<3, got 5")
}

@(test)
checking_policy_continues_walk :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#no_bounds_check {\n_ = 1\n}\nnosuchfn()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuchfn")
}

@(test)
checking_policy_single_statement_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3}\n#bounds_check _ = a[5]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '5' is out of bounds range 0..<3, got 5")
}

@(test)
checking_policy_single_statement_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3}\n#no_bounds_check _ = a[5]\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
checking_policy_negative_reenable_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#no_bounds_check {\na := [3]int{1, 2, 3}\n#bounds_check {\nx := a[-1]\n_ = x\n}\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM012")
	testing.expect_value(t, c.messages[0].message, "Index '-1' cannot be a negative value, got -1")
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
	testing.expect_value(t, c.messages[0].message, "'s' of type 'struct {x: int}' has no field 'z'")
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
select_arrow_outside_call_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct{x: int}\nmain :: proc() {\nv: Vec\np := &v\ny := p->x\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "Illegal use of -> selector shorthand outside of a call")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tSuggestion: Did you mean 'p.x'?")
	testing.expect_value(t, c.messages[0].primary.start, u64(72))
	testing.expect_value(t, c.messages[0].primary.end, u64(76))
}

@(test)
select_arrow_call_callee_checks_like_dot :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct{x: int, f: proc(^Vec)}\nmain :: proc() {\nv: Vec\np := &v\np->f()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
select_arrow_call_missing_field_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct{x: int}\nmain :: proc() {\nv: Vec\np := &v\np->nosuch()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'p' of type '^Vec' has no field 'nosuch'")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1, 2}\nmain :: proc() {\n_ = v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_keyed_checks_without_findings :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = 1}\nmain :: proc() {\n_ = v\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
composite_unknown_field_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = 1, z = 2}\nmain :: proc() {\n_ = v\n}\n")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = 1, x = 2}\nmain :: proc() {\n_ = v\n}\n")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1, y = 2}\nmain :: proc() {\n_ = v\n}\n")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1}\nmain :: proc() {\n_ = v\n}\n")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{1, 2, 3}\nmain :: proc() {\n_ = v\n}\n")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = \"s\", y = 2}\nmain :: proc() {\n_ = v\n}\n")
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
	result, ok := check_source(t, &c, "package main\nVec :: struct {x, y: int}\nv := Vec{x = nowhere}\nmain :: proc() {\n_ = v\n}\n")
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
	testing.expect(t, result.diagnostics == 0, c.messages[0].message)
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
body_range_induction_shadows_param :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: string) {\nfor x in 0..<3 {\n_ = undefined\n}\n}\n")
	if !ok {
		return
	}
	// The induction variable shadows the parameter, so the body
	// still walks and the body finding reports at its own site.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined")
	testing.expect_value(t, c.messages[0].primary.start, u64(57))
	testing.expect_value(t, c.messages[0].primary.end, u64(66))
}

@(test)
body_range_duplicate_induction_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor x, x in 0..<3 {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	// Both induction names declare in the header scope, so the
	// duplicate reports a same-scope redeclaration at the later
	// name, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'x' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(37))
	testing.expect_value(t, c.messages[0].primary.end, u64(37))
}

@(test)
body_bare_block_walks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n{\n_ = undefined\n}\n}\n")
	if !ok {
		return
	}
	// A bare block walks like any other block scope, so findings
	// inside it report at their own sites.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}

@(test)
body_reverse_range_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#reverse for i in 0..<3 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "#reverse for is not supported with ranges, prefer an explicit for loop with init, condition, and post arguments")
}

@(test)
body_reverse_map_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm : map[int]int\n#reverse for k in m {\n_ = k\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "#reverse for is not supported for map types, as maps are unordered")
}

@(test)
body_reverse_array_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\na := [3]int{1, 2, 3}\n#reverse for v in a {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_unroll_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll for i in 0..<3 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_unroll_body_checks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll for i in 0..<3 {\n_ = nosuch\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuch")
}

@(test)
body_unroll_break_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll for i in 0..<3 {\nbreak\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "'break' only allowed in non-inline loops or 'switch' statements")
}

@(test)
body_unroll_continue_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll for i in 0..<3 {\ncontinue\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "'continue' only allowed in non-inline loops")
}

@(test)
body_unroll_enum_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nmain :: proc() {\n#unroll for e in E {\n_ = e\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_unroll_labeled_escape_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nouter: for j in 0..<2 {\n#unroll for i in 0..<3 {\nbreak outer\n}\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_unroll_amount_low_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll(0) for i in 0..<3 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Expected a constant integer >= 1 for #unroll, got 0")
}

@(test)
body_unroll_amount_nonconst_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nn := 2\n#unroll(n) for i in 0..<4 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Expected a constant integer for #unroll, got 'n'")
}

@(test)
body_unroll_arity_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll(2, 3) for i in 0..<4 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "#unroll only supports a single argument for the unroll per loop amount")
}

@(test)
body_unroll_named_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n#unroll(n = 2) for i in 0..<4 {\n_ = i\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "#unroll does not yet support named arguments")
}

@(test)
body_for_post_only_walks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nk := 0\nfor ; ; k += 1 {\n_ = undefined\nbreak\n}\n_ = k\n}\n")
	if !ok {
		return
	}
	// A post clause without an initializer or condition still
	// walks, so the body finding reports at its own site.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined")
	testing.expect_value(t, c.messages[0].primary.start, u64(58))
	testing.expect_value(t, c.messages[0].primary.end, u64(67))
}

@(test)
body_const_hides_block_variable :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv := 1\nC :: v\n_ = C\n}\n")
	if !ok {
		return
	}
	// Constants evaluate before block variables, so a same-block
	// variable stays undeclared in a constant value.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: v")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
body_const_skips_to_outer_binding :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv :: 100\n{\nv := 1\nC :: v\n_ = C\n}\n_ = v\n}\n")
	if !ok {
		return
	}
	// The hidden inner variable falls through to the outer
	// constant, so the constant value checks clean.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_invalid_use_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nC :: nosuch\nD :: C\n_, _ = C, D\n}\n")
	if !ok {
		return
	}
	// Using a concluded-but-invalid constant concludes invalid
	// instead of deferring, reporting at the use.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuch")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Invalid declaration value 'C'")
}

@(test)
body_const_proc_value_stays_visible :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nf :: proc(x: int) -> int {\nreturn x\n}\nE :: f\n_ = E(1)\n}\n")
	if !ok {
		return
	}
	// A concluded `::` name is a constant even when its value is
	// a procedure, so later constant values keep seeing it.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_paren_followon_unwraps :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: (1 + undefined)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Parentheses are transparent to evaluation, so the
	// invalid-declaration follow-on locates the inner value.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Invalid declaration value '1 + undefined'")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: undefined")
}

@(test)
body_const_paren_notconst_unwraps :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(s: int) {\nC :: (s + 1)\n_ = C\n}\nmain :: proc() {\nfoo(1)\n}\n")
	if !ok {
		return
	}
	// The not-a-constant diagnostic locates the inner value too.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "'s + 1' is not a compile-time known constant")
	testing.expect_value(t, c.messages[0].primary.start, u64(41))
	testing.expect_value(t, c.messages[0].primary.end, u64(46))
}

@(test)
body_const_alias_declares :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: int\ny: x = 1\n_ = y\n}\n")
	if !ok {
		return
	}
	// A constant value that resolves as a type declares a type
	// alias instead of evaluating a value.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_const_alias_result_shadow :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (res: int) {\nres :: int\nreturn 1\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// The alias still reports the direct-shadow shape at the
	// name and never declares, so later uses see the result.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Direct shadowing of the named return value 'res' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
}

@(test)
body_const_trailing_concat_whole :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(s: string) {\nC :: \"x\" + s\n_ = C\n}\nmain :: proc() {\nfoo(\"a\")\n}\n")
	if !ok {
		return
	}
	// A constant leading side locates the whole binary with no
	// invalid-declaration follow-on.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(50))
}

@(test)
body_for_iterate_struct_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\ns := S{1}\nfor v in s {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 's' of type 'S'")
	testing.expect_value(t, c.messages[1].code, "SEM025")
}

@(test)
body_for_iterate_nil_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor v in nil {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 'nil' of type 'untyped nil'")
	testing.expect_value(t, c.messages[1].code, "SEM025")
}

@(test)
body_for_distinct_string_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct string\nf :: proc(d: D) {\nfor c in d {\n_ = c\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_for_distinct_array_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct [3]int\nf :: proc(d: D) {\nfor v in d {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_for_iterate_alias_first_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: S\nS :: struct {x: int}\nmain :: proc() {\na := A{1}\nfor v in a {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	// The alias resolves forward and the diagnostic names the definition.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 'a' of type 'S'")
	testing.expect_value(t, c.messages[1].code, "SEM025")
}

@(test)
body_for_iterate_local_alias_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\nA :: S\na := A{1}\nfor v in a {\n_ = v\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 'a' of type 'S'")
	testing.expect_value(t, c.messages[1].code, "SEM025")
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
body_partial_enum_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nf :: proc(e: E) {\n#partial switch e {\ncase .A:\n_ = 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_partial_non_enum_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: int) {\n#partial switch x {\ncase 1:\n_ = 1\ncase \"s\":\n_ = 2\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "#partial switch statement can be only used with an enum type")
	testing.expect_value(t, c.messages[1].code, "SEM021")
}

@(test)
body_partial_tagless_rejects :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\n#partial switch {\ncase true:\n_ = 1\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM021")
	testing.expect_value(t, c.messages[0].message, "#partial switch statement can be only used with an enum type")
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
	testing.expect_value(t, c.messages[0].primary.start, u64(64))
	testing.expect_value(t, c.messages[0].primary.end, u64(64))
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
body_unwrap_preserves_malformed_start_fallback :: proc(t: ^testing.T) {
	nodes := [?]syntax.Node{
		{kind = .Parenthesized_Expression, span = {1, 1, 10}},
		{kind = .Operator, parent = 1, span = {1, 1, 2}},
		{kind = .Parenthesized_Expression, parent = 1, span = {1, 2, 9}},
		{kind = .Call_Expression, parent = 3, span = {1, 3, 8}},
	}
	testing.expect_value(t, body_unwrap_value(nodes[:], 1), syntax.Node_ID(4))
	testing.expect_value(t, body_unwrap_value_start(nodes[:], 1, 77), u64(3))
	malformed := [?]syntax.Node{
		{kind = .Parenthesized_Expression, span = {1, 1, 10}},
		{kind = .Operator, parent = 1, span = {1, 1, 2}},
	}
	testing.expect_value(t, body_unwrap_value(malformed[:], 1), syntax.Node_ID(1))
	testing.expect_value(t, body_unwrap_value_start(malformed[:], 1, 77), u64(77))
	testing.expect_value(t, body_unwrap_value_start(malformed[:], 99, 77), u64(77))
	nested_malformed := [?]syntax.Node{
		{kind = .Parenthesized_Expression, span = {1, 1, 10}},
		{kind = .Parenthesized_Expression, parent = 1, span = {1, 2, 9}},
	}
	testing.expect_value(t, body_unwrap_value_start(nested_malformed[:], 1, 77), u64(77))
	wide: [BODY_KIDS + 2]syntax.Node
	wide[0] = {kind = .Parenthesized_Expression, span = {1, 1, 10}}
	for i in 1..<len(wide) {wide[i] = {kind = .Operator, parent = 1}}
	testing.expect_value(t, body_unwrap_value_start(wide[:], 1, 77), u64(77))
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
body_blank_untyped_assigns_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> int {\n_ = 1\nreturn 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_blank_assign_needs_return :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> (v: int, ok: bool) {\n_ = 1\n}\n")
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
body_blank_nil_assign_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() {\n_ = nil\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Use of untyped nil in assignment to '_' identifier")
}

@(test)
body_or_else_rejected_pair_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ng :: proc() -> (int, string) {\nreturn 1, \"s\"\n}\nmain :: proc() {\nx := g() or_else 0\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM034")
	testing.expect_value(t, c.messages[0].message, "'or_else' expects an \"optional ok\" like value, or an n-valued expression where the last value is either a boolean or can be compared against 'nil', got string")
}

@(test)
body_or_break_defer_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> (int, bool) {\nreturn 1, true\n}\nmain :: proc() {\nfor i in 0..<3 {\ndefer f() or_break\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM034")
	testing.expect_value(t, c.messages[0].message, "'or_break' cannot be used within a 'defer'")
}

@(test)
body_loop_shadow_map_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := map[int]int{}\nx := 1\nfor x in m {\nbreak\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "'x' shadows a previous declaration which might be ambiguous with 'for (x in m)'")
}

@(test)
body_unroll_map_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nm := map[int]int{}\n#unroll for x in m {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 'm' of type 'map[int]int' in an '#unroll for' statement")
}

@(test)
body_unroll_slice_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ns := []int{1, 2}\n#unroll for x in s {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over 's' of type '[]int' in an '#unroll for' statement")
}

@(test)
body_unroll_splat_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> (int, bool) {\nreturn 1, true\n}\nmain :: proc() {\n#unroll for x in f() {\n_ = x\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "2-valued expression found where single value expected")
}

@(test)
body_type_iterable_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfor x in int {\nbreak\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Cannot iterate over the type 'int'")
}

@(test)
body_bit_set_entry_bounds_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ns := bit_set[0..<3]{5}\n_ = s\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Bit field value out of bounds, 5 (5) not in the range 0 .. 2")
}

@(test)
body_bit_set_two_names_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ns := bit_set[0..<3]{1}\nfor y, z in s {\n_, _ = y, z\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM020")
	testing.expect_value(t, c.messages[0].message, "Expected a maximum of 1 identifier, got 2")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: z")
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
body_nested_forward_proc_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np := foo()\n_ = p\nfoo :: proc() -> int {\nreturn 7\n}\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_forward_const_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np := C\n_ = p\nC :: 7\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_shadow_const_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nC := \"outer\"\nmain :: proc() {\np := C\n_ = p\n_ = C\nC :: 7\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_var_use_before_decl_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\np := x\n_ = p\nx := 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: x")
}

@(test)
body_sig_undeclared_param_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(x: zzz) {\ny := qqq\n_, _ = x, y\n}\nmain :: proc() {\nfoo(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: zzz")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: qqq")
	testing.expect_value(t, c.messages[2].code, "SEM015")
	testing.expect_value(t, c.messages[2].message, "Cannot assign value '1' of type 'untyped integer' to 'invalid type' in a procedure argument")
}

@(test)
body_sig_undeclared_result_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> zzz {\nreturn 1\n}\nmain :: proc() {\nfoo()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: zzz")
	testing.expect_value(t, c.messages[1].code, "SEM018")
	testing.expect_value(t, c.messages[1].message, "Cannot assign value '1' of type 'untyped integer' to 'invalid type' in return statement")
}

@(test)
body_forward_param_type_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nFoo :: struct { n: int }\nfoo :: proc(x: Foo) {\n_ = x\n}\nmain :: proc() {\nf: Foo = {n = 1}\nfoo(f)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_recursion_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfact :: proc(n: int) -> int {\nif n <= 1 {\nreturn 1\n}\nreturn n * fact(n - 1)\n}\nmain :: proc() {\n_ = fact(5)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_stub_use_counts_for_arity :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(x: zzz) {\n_, _ = x\n}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	// A stubbed name counts as a value instead of deferring the
	// statement, so the arity check fires around the finding.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: zzz")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Assignment count mismatch '2' = '1'")
}

@(test)
body_assign_mismatch_first_target :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nabcdef := 0\nabcdef, _ = x\nx := 1\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Assignment count mismatch '2' = '1'")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: x")
}

@(test)
body_nested_call_checks_arity :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo :: proc(x: int) -> int {\nreturn x\n}\nfoo(1, 2)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Too many arguments for 'foo', expected 1 arguments, got 2")
}

@(test)
body_nested_call_checks_missing :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo :: proc(x: int) -> int {\nreturn x\n}\nfoo()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Parameter 'x' of type 'int' is missing in procedure call")
}

@(test)
body_nested_call_checks_argument :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo :: proc(x: int) -> int {\nreturn x\n}\ny := foo(\"s\")\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
body_nested_call_result_checks :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo :: proc(x: int) -> int {\nreturn x\n}\ny: string = foo(1)\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'foo(1)' of type 'int' to 'string' in a variable declaration")
}

@(test)
body_declare_alias_goal_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMyInt :: int\nmain :: proc() {\nx: MyInt = \"s\"\n_ = x\n}\n")
	if !ok {
		return
	}
	// Transparent alias goals render their definition.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
body_const_alias_goal_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nT2 :: S\nmain :: proc() {\nC: T2 : 1\n_ = C\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
}

@(test)
body_assign_struct_goal_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\nx := S{1}\nx = 1\n_ = x\n}\n")
	if !ok {
		return
	}
	// Bare assignment targets name the definition.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
}

@(test)
body_assign_proc_goal_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nP :: proc()\nq :: proc() {}\nmain :: proc() {\nx: P = q\nx = 1\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'P' from 'untyped integer'")
}

@(test)
body_compound_struct_goal_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct {x: int}\nmain :: proc() {\nx := S{1}\nx += 1\n_ = x\n}\n")
	if !ok {
		return
	}
	// Compound goals render like plain assignment goals.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1' to 'S' from 'untyped integer'")
}

@(test)
body_sig_default_convert_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMyInt :: int\nf :: proc(x: MyInt = \"s\") -> int {\nreturn x\n}\nmain :: proc() {\n_ = f()\n}\n")
	if !ok {
		return
	}
	// An invalid default reports once at the declaration; the
	// call stays quiet instead of reporting missing.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM017")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
body_sig_default_bare_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(a: int, b: int = a) {\n_, _ = a, b\n}\nmain :: proc() {\nf(1)\n}\n")
	if !ok {
		return
	}
	// A bare parameter default reports, then the call reports
	// the missing argument it no longer fills.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM017")
	testing.expect_value(t, c.messages[0].message, "Default parameter cannot be another parameter")
	testing.expect_value(t, c.messages[1].code, "SEM015")
}

@(test)
body_sig_result_default_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc() -> (x: int = \"s\") {\nreturn 1\n}\nmain :: proc() {\n_ = f()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM017")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
body_sig_default_forward_single :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMyInt :: int\nf :: proc(x: MyInt = \"s\") {\ny := later()\n_ = y\n_ = x\n}\nlater :: proc() -> int {\nreturn 1\n}\nmain :: proc() {\nf()\n}\n")
	if !ok {
		return
	}
	// A default finding reports once even when the body
	// defers for forward references on another pass.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM017")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
}

@(test)
body_nested_bad_signature_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo := proc(x: zzz) {\n_, _ = x\n}\nfoo(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: zzz")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Assignment count mismatch '2' = '1'")
	testing.expect_value(t, c.messages[2].code, "SEM015")
	testing.expect_value(t, c.messages[2].message, "Cannot assign value '1' of type 'untyped integer' to 'invalid type' in a procedure argument")
}

@(test)
body_nested_forward_signature_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo :: proc(x: Bar) -> int {\nreturn x.n\n}\nBar :: struct { n: int }\nb: Bar = {n = 1}\n_ = foo(b)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_nested_alias_call_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nfoo :: proc(x: int) -> int {\nreturn x\n}\nf := foo\ny := f(1)\n_ = y\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_mutual_recursion_silent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\na :: proc() {\nb()\n}\nb :: proc() {\na()\n}\nmain :: proc() {\na()\n}\n")
	if !ok {
		return
	}
	// Dependency cycles stay silent by design: neither callee is
	// provably absent, so neither reports.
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
body_nested_proc_sibling_constant_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nhelp :: proc() {\n}\nwork :: proc() {\nhelp()\n}\nwork()\n}\n")
	if !ok {
		return
	}
	// Sibling procedures resolve through their type rows, so the
	// call checks instead of stalling silently.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.skipped, 0)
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
@(test)
body_param_shadow_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(x: int) -> int {\nx := 2\nreturn x\n}\nmain :: proc() {\n_ = foo(1)\n}\n")
	if !ok {
		return
	}
	// Body-level declarations shadow parameters in the nested
	// body scope, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_result_shadow_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (res: int) {\nres := 2\nreturn res\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// Directly shadowing a named result reports once at the name
	// point with the result declaration as the label.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Direct shadowing of the named return value 'res' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
	testing.expect(t, len(c.messages[0].labels) == 1, "result shadow names its result declaration")
	testing.expect_value(t, c.messages[0].labels[0].span.start, u64(31))
}
@(test)
body_result_shadow_double_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (res: int) {\nres = 0\nres := 1\nres := 2\nreturn res\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// Rejected shadows never declare, so each one reports again.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Direct shadowing of the named return value 'res' in this scope")
	testing.expect_value(t, c.messages[1].code, "SEM030")
	testing.expect_value(t, c.messages[1].message, "Direct shadowing of the named return value 'res' in this scope")
}
@(test)
body_result_shadow_const_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (res: int) {\nres :: 2\nreturn res\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// Constant declarations shadow results too, reporting once
	// at the statement even though pre-recording sees the name.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Direct shadowing of the named return value 'res' in this scope")
}
@(test)
body_result_shadow_nested_accepts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (res: int) {\nres = 1\n{\nres := 2\n_ = res\n}\nreturn res\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// Deeper blocks shadow named results normally.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_same_scope_redeclaration_point :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := 1\nx := 2\n_ = x\n}\n")
	if !ok {
		return
	}
	// Same-scope redeclarations locate a point at the later name,
	// matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM001")
	testing.expect_value(t, c.messages[0].message, "Redeclaration of 'x' in this scope")
	testing.expect_value(t, c.messages[0].primary.start, u64(37))
	testing.expect_value(t, c.messages[0].primary.end, u64(37))
}
@(test)
body_param_shadow_value_uses_shadow :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(x: int) -> int {\nx := 2\ny := x + 1\nreturn y\n}\nmain :: proc() {\n_ = foo(1)\n}\n")
	if !ok {
		return
	}
	// Later uses see the shadowing declaration.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_const_undeclared_suppresses_followon :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: undefined_name\n_ = x\n}\n")
	if !ok {
		return
	}
	// An undeclared const value already concluded at the use, so
	// no invalid-declaration follow-on reports.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}
@(test)
body_const_poison_expression_suppresses :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: undefined_name + 1\n_ = x\n}\n")
	if !ok {
		return
	}
	// A leading undeclared name means the value never got off the
	// ground, so the composition stays silent too.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}
@(test)
body_const_undeclared_call_suppresses :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: nosuch()\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuch")
}
@(test)
body_const_annotated_undeclared_suppresses :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: string : undefined_name\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined_name")
}
@(test)
body_const_domain_failure_keeps_invalid_decl :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(s: string) {\nC :: s + \"x\"\n_ = C\n}\nmain :: proc() {\nfoo(\"a\")\n}\n")
	if !ok {
		return
	}
	// A domain failure means the composition itself ran, so the
	// invalid-declaration shape stays.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Invalid declaration value 's + \"x\"'")
	testing.expect_value(t, c.messages[1].code, "SEM009")
}
@(test)
body_const_trailing_undeclared_keeps :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: \"a\" + undefined\n_ = x\n}\n")
	if !ok {
		return
	}
	// A trailing undeclared name leaves a valid prefix behind, so
	// the composition itself stays invalid.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Invalid declaration value '\"a\" + undefined'")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: undefined")
}
@(test)
body_const_paren_leading_suppresses :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx :: (undefined + 1)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Parentheses are transparent: the inner leading failure
	// still suppresses the follow-on.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: undefined")
}
@(test)
body_const_stubbed_keeps_invalid_decl :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(x: zzz) {\nC :: x\n_ = C\n}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	// A resolvable-but-poisoned stub still takes the follow-on:
	// only unresolvable uses suppress it.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: zzz")
	testing.expect_value(t, c.messages[1].code, "SEM016")
	testing.expect_value(t, c.messages[1].message, "Invalid declaration value 'x'")
}
@(test)
body_const_concat_reports_operator_point :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(s: string) {\nC :: s + \"x\"\n_ = C\n}\nmain :: proc() {\nfoo(\"a\")\n}\n")
	if !ok {
		return
	}
	// Non-constant concatenation locates a point at the operator,
	// matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[1].code, "SEM009")
	testing.expect_value(t, c.messages[1].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, c.messages[1].primary.start, u64(45))
	testing.expect_value(t, c.messages[1].primary.end, u64(45))
}
@(test)
body_var_concat_reports_operator_point :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(s: string) {\nv := s + \"x\"\n_ = v\n}\nmain :: proc() {\nfoo(\"a\")\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, c.messages[0].primary.start, u64(45))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}
@(test)
body_non_proc_var_call_reports_callee :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nv := 1\n_ = v()\n}\n")
	if !ok {
		return
	}
	// A variable callee reports at the callee span with its
	// type, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot call a non-procedure: 'v' of type 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(41))
	testing.expect_value(t, c.messages[0].primary.end, u64(42))
}
@(test)
body_non_proc_const_call_reports_domain :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nC :: 5\n_ = C()\n}\n")
	if !ok {
		return
	}
	// An unannotated constant callee keeps its untyped domain.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot call a non-procedure: 'C' of type 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(41))
	testing.expect_value(t, c.messages[0].primary.end, u64(42))
}
@(test)
body_non_proc_annotated_const_reports_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nC: int : 5\n_ = C()\n}\n")
	if !ok {
		return
	}
	// An annotated constant callee keeps its declared type.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM015")
	testing.expect_value(t, c.messages[0].message, "Cannot call a non-procedure: 'C' of type 'int'")
}
@(test)
body_type_name_call_stays_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMyInt :: int\nmain :: proc() {\n_ = MyInt(300)\n}\n")
	if !ok {
		return
	}
	// Conversions through type names are not procedure calls
	// and stay silent.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_shadowed_result_call_reports_callee :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (res: int) {\nres := proc() -> int {\n_ = nosuch\nreturn 1\n}\nreturn res()\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// A rejected shadow still checks its value: the stray use
	// reports, and the shadow name calls as its value type.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].code, "SEM030")
	testing.expect_value(t, c.messages[0].message, "Direct shadowing of the named return value 'res' in this scope")
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: nosuch")
	testing.expect_value(t, c.messages[2].code, "SEM015")
	testing.expect_value(t, c.messages[2].message, "Cannot call a non-procedure: 'res' of type 'int'")
	testing.expect_value(t, c.messages[2].primary.start, u64(95))
	testing.expect_value(t, c.messages[2].primary.end, u64(98))
}
@(test)
body_whole_exponent_literal_records :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nE3 := 1e3\n_ = E3\n}\n")
	if !ok {
		return
	}
	// Scientific integer literals record instead of failing the
	// pipeline.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_dotted_whole_declare_domain :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: string = 3.0\n_ = x\n}\n")
	if !ok {
		return
	}
	// A whole-valued decimal literal keeps its float domain with an
	// integer folded tail, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '3.0' to 'string' from 'untyped float', got 3")
}
@(test)
body_exponent_integer_declare_domain :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\ny: string = 1e3\n_ = y\n}\n")
	if !ok {
		return
	}
	// A dotless exponent literal stays an integer, matching the
	// reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1e3' to 'string' from 'untyped integer', got 1000")
}
@(test)
body_conversion_builtin_overflow_reports_notes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := u8(300)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Builtin type names in callee position convert through the
	// shared cast checker with the reference head and notes.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast '300' as 'u8' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].primary.start, u64(38))
	testing.expect_value(t, c.messages[0].primary.end, u64(41))
	testing.expect_value(t, len(c.messages[0].notes), 2)
	testing.expect_value(t, c.messages[0].notes[0], "\t'300' cannot be represented as the type 'u8'")
	testing.expect_value(t, c.messages[0].notes[1], "\tThe maximum value that can be represented by 'u8' is '255'")
}
@(test)
body_conversion_clean_answers_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := u8(5)\n_ = x\n}\n")
	if !ok {
		return
	}
	// A representable conversion answers with no findings.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_conversion_union_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union {int, string}\nmain :: proc() {\nx := U(1)\n_ = x\n}\n")
	if !ok {
		return
	}
	// A union conversion fitting one variant concludes cleanly.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_conversion_union_reject_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nU :: union {int, string}\nmain :: proc() {\nx := U(1.5)\n_ = x\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot convert untyped value '1.5' to 'U' from 'untyped float'")
}
@(test)
body_conversion_arity_reports_at_call :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := u8(1, 2)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Extra arguments report at the whole call without evaluating.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Too many arguments in conversion to 'u8'")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(43))
	missing: check_case
	missing_result, missing_ok := check_source(t, &missing, "package main\nmain :: proc() {\nx := u8()\n_ = x\n}\n")
	if !missing_ok {
		return
	}
	testing.expect_value(t, missing_result.error, Check_Error.None)
	testing.expect_value(t, missing_result.diagnostics, 1)
	testing.expect_value(t, missing.messages[0].message, "Missing argument in conversion to 'u8'")
	testing.expect_value(t, missing.messages[0].primary.start, u64(35))
	testing.expect_value(t, missing.messages[0].primary.end, u64(39))
}
@(test)
body_conversion_named_then_converts :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := u8(v = 300)\n_ = x\n}\n")
	if !ok {
		return
	}
	// A lone `field = value` reports at the whole call, then its
	// value still converts for follow-on findings.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "'field = value' cannot be used in a type conversion")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(46))
	testing.expect_value(t, c.messages[1].message, "Cannot cast '300' as 'u8' from 'untyped integer'")
	testing.expect_value(t, c.messages[1].primary.start, u64(42))
	testing.expect_value(t, c.messages[1].primary.end, u64(45))
}
@(test)
body_conversion_mixture_reports_divergent :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx := u8(1, v = 2)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Mixed arguments report once at the first divergent argument
	// with no evaluation.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Mixture of 'field = value' and value elements in a type conversion is not allowed")
	testing.expect_value(t, c.messages[0].primary.start, u64(41))
	testing.expect_value(t, c.messages[0].primary.end, u64(46))
}
@(test)
body_conversion_nominal_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMyInt :: distinct int\nColor :: enum { Red, Green, Blue }\nmain :: proc() {\nx := MyInt(300)\ny := Color(200)\n_ = x\n_ = y\n}\n")
	if !ok {
		return
	}
	// Nominal type names convert with no findings.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_conversion_nominal_overflow_names_type :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nMyInt :: distinct int\nmain :: proc() {\nx := MyInt(300.5)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Nominal goals keep their name in the head and notes.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot cast '300.5' as 'MyInt' from 'untyped float'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\t601.0/2 cannot be represented without truncation/rounding as the type 'MyInt'")
}
@(test)
body_conversion_void_arg_reports_use :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nnoret :: proc() {}\nmain :: proc() {\nx := u8(noret())\n_ = x\n}\n")
	if !ok {
		return
	}
	// Void calls gate at the value span with the value-use shape.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "'noret()' used as a value")
	testing.expect_value(t, c.messages[0].primary.start, u64(57))
	testing.expect_value(t, c.messages[0].primary.end, u64(64))
}
@(test)
body_conversion_shadowed_builtin_calls_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nu8 := 5\nx := u8(3)\n_ = x\n}\n")
	if !ok {
		return
	}
	// A shadowing local wins over the builtin: the call checks as
	// a non-procedure callee, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot call a non-procedure: 'u8' of type 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(43))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}
@(test)
body_shared_result_counts_two :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (a, b: int) {\na = 1\nb = 2\nreturn a, b\n}\nmain :: proc() {\n_, _ = foo()\n}\n")
	if !ok {
		return
	}
	// One shared result declaration binds every name, so the
	// two-result call checks clean, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
@(test)
body_shared_result_short_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (a, b: int) {\nreturn 1\n}\nmain :: proc() {\n_, _ = foo()\n}\n")
	if !ok {
		return
	}
	// A short return against a shared declaration reports two
	// expected, and the call below checks clean.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Expected 2 return values, got 1 (untyped integer)")
}
@(test)
body_paren_declare_reports_source :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: u8 = (300)\n_ = x\n}\n")
	if !ok {
		return
	}
	// Parenthesized values spell as written in the `from` slot,
	// matching the reference; the bound detail rides in the
	// message as with every implicit conversion.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert numeric value '300' from '(300)' to 'u8' from 'untyped integer'")
	testing.expect_value(t, c.messages[0].notes[0], "\tThe maximum value that can be represented by 'u8' is '255'")
}
@(test)
body_cascade_annotated_reports_all :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: string = nosuch1\ny: string = nosuch2\n_, _ = x, y\n}\n")
	if !ok {
		return
	}
	// A failing annotated declaration never suppresses later
	// ones: every finding surfaces, matching the reference.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuch1")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: nosuch2")
}
@(test)
body_cascade_mixed_kinds_report :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: string = 5\ny: string = nosuch\n_, _ = x, y\n}\n")
	if !ok {
		return
	}
	// Conversion and resolution findings cascade across annotated
	// declarations in either order.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '5' to 'string' from 'untyped integer', got 5")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: nosuch")
}
@(test)
body_cascade_bad_type_evaluates_value :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nx: nosuchtype = nosuchval\n_ = x\n}\n")
	if !ok {
		return
	}
	// A missing annotation type still evaluates its value for
	// follow-on findings before declaring untyped.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Undeclared name: nosuchtype")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: nosuchval")
}
@(test)
body_paren_return_reports_source :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> string {\nreturn (300)\n}\nmain :: proc() {\n_ = foo()\n}\n")
	if !ok {
		return
	}
	// Parenthesized return values spell as written too.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '(300)' to 'string' from 'untyped integer', got 300")
}
@(test)
body_shared_result_assigns_two :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc() -> (a, b: int) {\na = 1\nb = 2\nreturn a, b\n}\nmain :: proc() {\nx, y := foo()\n_, _ = x, y\n}\n")
	if !ok {
		return
	}
	// Destructuring a shared-declaration call binds both names.
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_compare_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nw: any\nmain :: proc() {\n\t_ = v == w;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, c.messages[0].primary.end, u64(55))
}

@(test)
body_any_ordered_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nw: any\nmain :: proc() {\n\t_ = v < w;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, c.messages[0].primary.end, u64(54))
}

@(test)
body_any_typed_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\ni: int\nmain :: proc() {\n\t_ = v == i;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '==' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(49))
	testing.expect_value(t, c.messages[0].primary.end, u64(55))
}

@(test)
body_any_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nmain :: proc() {\n\t_ = v == 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'any' from 'untyped integer', got 1")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
body_any_float_convert_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nmain :: proc() {\n\t_ = v == 1.5;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1.5' to 'any' from 'untyped float', got 3.0/2")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(50))
}

@(test)
body_any_arith_mismatch_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\ni: int\nmain :: proc() {\n\t_ = v + i;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 'v + i' : 'any' vs 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(51))
	testing.expect_value(t, c.messages[0].primary.end, u64(51))
}

@(test)
body_any_convert_accept :: proc(t: ^testing.T) {
	// Untyped and typed values conclude into `any` in every
	// conversion position.
	declared: check_case
	declared_result, declared_ok := check_source(t, &declared, "package main\nmain :: proc() {\n\tx: any = 1\n\t_ = x\n}\n")
	if !declared_ok {
		return
	}
	testing.expect_value(t, declared_result.error, Check_Error.None)
	testing.expect_value(t, declared_result.diagnostics, 0)
	assigned: check_case
	assigned_result, assigned_ok := check_source(t, &assigned, "package main\nmain :: proc() {\n\tx: any\n\tx = 1\n\t_ = x\n}\n")
	if !assigned_ok {
		return
	}
	testing.expect_value(t, assigned_result.error, Check_Error.None)
	testing.expect_value(t, assigned_result.diagnostics, 0)
	called: check_case
	called_result, called_ok := check_source(t, &called, "package main\nfoo :: proc(x: any) {\n\t_ = x\n}\nmain :: proc() {\n\tfoo(1)\n}\n")
	if !called_ok {
		return
	}
	testing.expect_value(t, called_result.error, Check_Error.None)
	testing.expect_value(t, called_result.diagnostics, 0)
	returned: check_case
	returned_result, returned_ok := check_source(t, &returned, "package main\nfoo :: proc() -> any {\n\treturn 1\n}\nmain :: proc() {\n\t_ = foo()\n}\n")
	if !returned_ok {
		return
	}
	testing.expect_value(t, returned_result.error, Check_Error.None)
	testing.expect_value(t, returned_result.diagnostics, 0)
	conversion: check_case
	conversion_result, conversion_ok := check_source(t, &conversion, "package main\nmain :: proc() {\n\tx := any(1)\n\t_ = x\n}\n")
	if !conversion_ok {
		return
	}
	testing.expect_value(t, conversion_result.error, Check_Error.None)
	testing.expect_value(t, conversion_result.diagnostics, 0)
}

@(test)
body_any_compound_shapes :: proc(t: ^testing.T) {
	// Untyped values convert strictly toward `any`.
	untyped: check_case
	untyped_result, untyped_ok := check_source(t, &untyped, "package main\nmain :: proc() {\n\tx: any = 1\n\tx += 1\n\t_ = x\n}\n")
	if !untyped_ok {
		return
	}
	testing.expect_value(t, untyped_result.error, Check_Error.None)
	testing.expect_value(t, untyped_result.diagnostics, 1)
	testing.expect_value(t, untyped.messages[0].code, "SEM016")
	testing.expect_value(t, untyped.messages[0].message, "Cannot convert '1' to 'any' from 'untyped integer', got 1")
	// Nil and typed outsiders take the binary mismatch shape at
	// the operator point.
	nothing: check_case
	nothing_result, nothing_ok := check_source(t, &nothing, "package main\nmain :: proc() {\n\tx: any = 1\n\tx += nil\n\t_ = x\n}\n")
	if !nothing_ok {
		return
	}
	testing.expect_value(t, nothing_result.error, Check_Error.None)
	testing.expect_value(t, nothing_result.diagnostics, 1)
	testing.expect_value(t, nothing.messages[0].code, "SEM009")
	testing.expect_value(t, nothing.messages[0].message, "Mismatched types in binary expression 'x += nil' : 'any' vs 'untyped nil'")
	typed: check_case
	typed_result, typed_ok := check_source(t, &typed, "package main\nmain :: proc() {\n\tx: any = 1\n\tn := 5\n\tx += n\n\t_ = x\n\t_ = n\n}\n")
	if !typed_ok {
		return
	}
	testing.expect_value(t, typed_result.error, Check_Error.None)
	testing.expect_value(t, typed_result.diagnostics, 1)
	testing.expect_value(t, typed.messages[0].code, "SEM009")
	testing.expect_value(t, typed.messages[0].message, "Mismatched types in binary expression 'x += n' : 'any' vs 'int'")
	// `any` values take the numeric domain error.
	paired: check_case
	paired_result, paired_ok := check_source(t, &paired, "package main\nmain :: proc() {\n\tx: any = 1\n\ty: any = 2\n\tx += y\n\t_ = x\n\t_ = y\n}\n")
	if !paired_ok {
		return
	}
	testing.expect_value(t, paired_result.error, Check_Error.None)
	testing.expect_value(t, paired_result.diagnostics, 1)
	testing.expect_value(t, paired.messages[0].code, "SEM016")
	testing.expect_value(t, paired.messages[0].message, "Operator '+=' is only allowed with numeric expressions")
}

@(test)
body_any_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nmain :: proc() {\n\t_ = v == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_context_value_accepts :: proc(t: ^testing.T) {
	// The implicit `context` value answers the hidden `Context`
	// type in every ordinary procedure, including nested ones.
	basic: check_case
	basic_result, basic_ok := check_source(t, &basic, "package main\nmain :: proc() {\n\tx := context\n\t_ = x\n}\n")
	if !basic_ok {
		return
	}
	testing.expect_value(t, basic_result.error, Check_Error.None)
	testing.expect_value(t, basic_result.diagnostics, 0)
	field: check_case
	field_result, field_ok := check_source(t, &field, "package main\nmain :: proc() {\n\tx := context.user_index\n\t_ = x\n}\n")
	if !field_ok {
		return
	}
	testing.expect_value(t, field_result.error, Check_Error.None)
	testing.expect_value(t, field_result.diagnostics, 0)
	assigned: check_case
	assigned_result, assigned_ok := check_source(t, &assigned, "package main\nmain :: proc() {\n\tcontext = context\n}\n")
	if !assigned_ok {
		return
	}
	testing.expect_value(t, assigned_result.error, Check_Error.None)
	testing.expect_value(t, assigned_result.diagnostics, 0)
	nested: check_case
	nested_result, nested_ok := check_source(t, &nested, "package main\nmain :: proc() {\n\tf := proc() { _ = context }\n\t_ = f\n}\n")
	if !nested_ok {
		return
	}
	testing.expect_value(t, nested_result.error, Check_Error.None)
	testing.expect_value(t, nested_result.diagnostics, 0)
}

@(test)
body_context_scope_reports :: proc(t: ^testing.T) {
	// File scope never carries `context`; every non-default
	// convention leaves it undefined.
	file: check_case
	file_result, file_ok := check_source(t, &file, "package main\nx := context\nmain :: proc() { _ = x }\n")
	if !file_ok {
		return
	}
	testing.expect_value(t, file_result.error, Check_Error.None)
	testing.expect_value(t, file_result.diagnostics, 1)
	testing.expect_value(t, file.messages[0].code, "SEM025")
	testing.expect_value(t, file.messages[0].message, "'context' is only allowed within procedures")
	flat: check_case
	flat_result, flat_ok := check_source(t, &flat, "package main\nfoo :: proc \"contextless\" () {\n\t_ = context\n}\nmain :: proc() { foo() }\n")
	if !flat_ok {
		return
	}
	testing.expect_value(t, flat_result.error, Check_Error.None)
	testing.expect_value(t, flat_result.diagnostics, 1)
	testing.expect_value(t, flat.messages[0].code, "SEM025")
	testing.expect_value(t, flat.messages[0].message, "'context' has not been defined within this scope")
	cconv: check_case
	cconv_result, cconv_ok := check_source(t, &cconv, "package main\nfoo :: proc \"c\" () {\n\t_ = context\n}\nmain :: proc() { foo() }\n")
	if !cconv_ok {
		return
	}
	testing.expect_value(t, cconv_result.error, Check_Error.None)
	testing.expect_value(t, cconv_result.diagnostics, 1)
	testing.expect_value(t, cconv.messages[0].code, "SEM025")
	testing.expect_value(t, cconv.messages[0].message, "'context' has not been defined within this scope")
	nested_flat: check_case
	nested_flat_result, nested_flat_ok := check_source(t, &nested_flat, "package main\nmain :: proc() {\n\tf := proc \"contextless\" () { _ = context }\n\t_ = f\n}\n")
	if !nested_flat_ok {
		return
	}
	testing.expect_value(t, nested_flat_result.error, Check_Error.None)
	testing.expect_value(t, nested_flat_result.diagnostics, 1)
	testing.expect_value(t, nested_flat.messages[0].code, "SEM025")
	testing.expect_value(t, nested_flat.messages[0].message, "'context' has not been defined within this scope")
}

@(test)
body_context_type_reports :: proc(t: ^testing.T) {
	// `context` never names a type: procedures with one report
	// the not-a-type shape, anything else its own scope shape.
	local: check_case
	local_result, local_ok := check_source(t, &local, "package main\nmain :: proc() {\n\tx: context\n\t_ = x\n}\n")
	if !local_ok {
		return
	}
	testing.expect_value(t, local_result.error, Check_Error.None)
	testing.expect_value(t, local_result.diagnostics, 1)
	testing.expect_value(t, local.messages[0].code, "SEM025")
	testing.expect_value(t, local.messages[0].message, "'context' is not a type")
	param: check_case
	param_result, param_ok := check_source(t, &param, "package main\nfoo :: proc(x: context) {\n\t_ = x\n}\nmain :: proc() {}\n")
	if !param_ok {
		return
	}
	testing.expect_value(t, param_result.error, Check_Error.None)
	testing.expect_value(t, param_result.diagnostics, 1)
	testing.expect_value(t, param.messages[0].code, "SEM025")
	testing.expect_value(t, param.messages[0].message, "'context' is not a type")
	file: check_case
	file_result, file_ok := check_source(t, &file, "package main\nx: context\nmain :: proc() { _ = x }\n")
	if !file_ok {
		return
	}
	testing.expect_value(t, file_result.error, Check_Error.None)
	testing.expect_value(t, file_result.diagnostics, 1)
	testing.expect_value(t, file.messages[0].code, "SEM025")
	testing.expect_value(t, file.messages[0].message, "'context' is only allowed within procedures")
}

@(test)
body_context_target_shapes :: proc(t: ^testing.T) {
	// Assignment targets carry the hidden `Context` type, so
	// values convert toward it; address and dereference keep
	// their operator shapes.
	whole: check_case
	whole_result, whole_ok := check_source(t, &whole, "package main\nmain :: proc() {\n\tcontext = 1\n}\n")
	if !whole_ok {
		return
	}
	testing.expect_value(t, whole_result.error, Check_Error.None)
	testing.expect_value(t, whole_result.diagnostics, 1)
	testing.expect_value(t, whole.messages[0].code, "SEM016")
	testing.expect_value(t, whole.messages[0].message, "Cannot convert untyped value '1' to 'Context' from 'untyped integer'")
	arith: check_case
	arith_result, arith_ok := check_source(t, &arith, "package main\nmain :: proc() {\n\tx := context + 1\n\t_ = x\n}\n")
	if !arith_ok {
		return
	}
	testing.expect_value(t, arith_result.error, Check_Error.None)
	testing.expect_value(t, arith_result.diagnostics, 1)
	testing.expect_value(t, arith.messages[0].code, "SEM009")
	testing.expect_value(t, arith.messages[0].message, "Cannot convert untyped value '1' to 'Context' from 'untyped integer'")
	taken: check_case
	taken_result, taken_ok := check_source(t, &taken, "package main\nmain :: proc() {\n\tp := &context\n\t_ = p\n}\n")
	if !taken_ok {
		return
	}
	testing.expect_value(t, taken_result.error, Check_Error.None)
	testing.expect_value(t, taken_result.diagnostics, 1)
	testing.expect_value(t, taken.messages[0].code, "SEM010")
	testing.expect_value(t, taken.messages[0].message, "Cannot take the pointer address of 'context'")
	deref: check_case
	deref_result, deref_ok := check_source(t, &deref, "package main\nmain :: proc() {\n\tx := context^\n\t_ = x\n}\n")
	if !deref_ok {
		return
	}
	testing.expect_value(t, deref_result.error, Check_Error.None)
	testing.expect_value(t, deref_result.diagnostics, 1)
	testing.expect_value(t, deref.messages[0].code, "SEM010")
	testing.expect_value(t, deref.messages[0].message, "Cannot dereference 'context' of type 'Context'")
}

@(test)
body_context_call_shapes :: proc(t: ^testing.T) {
	// Calls through `context` report the non-procedure shape;
	// typed defaults convert with the signature rules.
	callee: check_case
	callee_result, callee_ok := check_source(t, &callee, "package main\nmain :: proc() {\n\tcontext()\n}\n")
	if !callee_ok {
		return
	}
	testing.expect_value(t, callee_result.error, Check_Error.None)
	testing.expect_value(t, callee_result.diagnostics, 1)
	testing.expect_value(t, callee.messages[0].code, "SEM015")
	testing.expect_value(t, callee.messages[0].message, "Cannot call a non-procedure: 'context' of type 'Context'")
	defaulted: check_case
	defaulted_result, defaulted_ok := check_source(t, &defaulted, "package main\nfoo :: proc(c: int = context) { _ = c }\nmain :: proc() {}\n")
	if !defaulted_ok {
		return
	}
	testing.expect_value(t, defaulted_result.error, Check_Error.None)
	testing.expect_value(t, defaulted_result.diagnostics, 1)
	testing.expect_value(t, defaulted.messages[0].code, "SEM017")
	testing.expect_value(t, defaulted.messages[0].message, "Cannot assign value 'context' of type 'Context' to 'int' in parameter value")
	returned: check_case
	returned_result, returned_ok := check_source(t, &returned, "package main\nfoo :: proc() -> int {\n\treturn context\n}\nmain :: proc() { _ = foo() }\n")
	if !returned_ok {
		return
	}
	testing.expect_value(t, returned_result.error, Check_Error.None)
	testing.expect_value(t, returned_result.diagnostics, 1)
	testing.expect_value(t, returned.messages[0].code, "SEM018")
	testing.expect_value(t, returned.messages[0].message, "Cannot assign value 'context' of type 'Context' to 'int' in return statement")
	fielded: check_case
	fielded_result, fielded_ok := check_source(t, &fielded, "package main\nmain :: proc() {\n\tcontext.allocator = 1\n}\n")
	if !fielded_ok {
		return
	}
	testing.expect_value(t, fielded_result.error, Check_Error.None)
	testing.expect_value(t, fielded_result.diagnostics, 1)
	testing.expect_value(t, fielded.messages[0].code, "SEM016")
	testing.expect_value(t, fielded.messages[0].message, "Cannot convert untyped value '1' to 'Allocator' from 'untyped integer'")
}

@(test)
body_context_capture_kept :: proc(t: ^testing.T) {
	// Nested literals see their own `context` but never outer
	// variables: captures keep reporting undeclared.
	inner: check_case
	inner_result, inner_ok := check_source(t, &inner, "package main\nmain :: proc() {\n\tf := proc() { _ = context }\n\t_ = f\n\t_ = context\n}\n")
	if !inner_ok {
		return
	}
	testing.expect_value(t, inner_result.error, Check_Error.None)
	testing.expect_value(t, inner_result.diagnostics, 0)
	outer: check_case
	outer_result, outer_ok := check_source(t, &outer, "package main\nmain :: proc() {\n\tx := 1\n\tf := proc() -> int { return x }\n\t_ = f\n}\n")
	if !outer_ok {
		return
	}
	testing.expect_value(t, outer_result.error, Check_Error.None)
	testing.expect_value(t, outer_result.diagnostics, 1)
	testing.expect_value(t, outer.messages[0].code, "SEM025")
	testing.expect_value(t, outer.messages[0].message, "Undeclared name: x")
	explicit: check_case
	explicit_result, explicit_ok := check_source(t, &explicit, "package main\nfoo :: proc \"odin\" () {\n\t_ = context\n}\nmain :: proc() { foo() }\n")
	if !explicit_ok {
		return
	}
	testing.expect_value(t, explicit_result.error, Check_Error.None)
	testing.expect_value(t, explicit_result.diagnostics, 0)
	sized: check_case
	sized_result, sized_ok := check_source(t, &sized, "package main\nmain :: proc() {\n\tx := size_of(context)\n\t_ = x\n}\n")
	if !sized_ok {
		return
	}
	testing.expect_value(t, sized_result.error, Check_Error.None)
	testing.expect_value(t, sized_result.diagnostics, 0)
}

@(test)
body_any_ordered_nil_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nmain :: proc() {\n\t_ = v < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'any' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
}

@(test)
body_nil_any_ordered_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nmain :: proc() {\n\t_ = nil < v;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Type 'untyped nil' is not simply comparable, so operator '<' is not defined for it.")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(49))
}

@(test)
body_any_deref_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nv: any\nmain :: proc() {\n\t_ = ^v;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "^ is used for pointer types, did you mean '&v'?")
	testing.expect_value(t, c.messages[0].primary.start, u64(42))
	testing.expect_value(t, c.messages[0].primary.end, u64(44))
}

@(test)
body_cstring_compare_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: cstring\nmain :: proc() {\n\t_ = s == \"lit\";\n\t_ = s != \"lit\";\n\t_ = s < \"lit\";\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cstring_concat_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: cstring\nmain :: proc() {\n\t_ = s + \"x\";\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, c.messages[0].primary.start, u64(48))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
body_cstring_concat_leading_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: cstring\nmain :: proc() {\n\t_ = \"x\" + s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "String concatenation is only allowed with constant strings")
	testing.expect_value(t, c.messages[0].primary.start, u64(46))
	testing.expect_value(t, c.messages[0].primary.end, u64(53))
}

@(test)
body_cstring_pair_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: cstring\nr: cstring\nmain :: proc() {\n\t_ = s == r;\n\t_ = s < r;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cstring_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ns: cstring\nmain :: proc() {\n\t_ = s == nil;\n\t_ = s < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_typeid_same_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nt: typeid\nu: typeid\nmain :: proc() {\n\t_ = t == t;\n\t_ = t == u;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_typeid_ordered_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nt: typeid\nu: typeid\nmain :: proc() {\n\t_ = t < u;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'typeid' and 'typeid'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, c.messages[0].primary.end, u64(60))
}

@(test)
body_typeid_nil_ordered_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nt: typeid\nmain :: proc() {\n\t_ = t < nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'typeid' and 'typeid'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(45))
	testing.expect_value(t, c.messages[0].primary.end, u64(52))
}

@(test)
body_typeid_nil_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nt: typeid\nmain :: proc() {\n\t_ = t == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_nil_init_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tv: any = nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cstring_nil_init_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: cstring = nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_typeid_nil_init_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tt: typeid = nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_nil_call_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake_any :: proc(v: any) {}\nmain :: proc() {\n\ttake_any(nil);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cstring_nil_call_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake_cs :: proc(s: cstring) {}\nmain :: proc() {\n\ttake_cs(nil);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_typeid_nil_call_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\ntake_ti :: proc(t: typeid) {}\nmain :: proc() {\n\ttake_ti(nil);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_nil_caret_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = ^nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "'nil' used as a type when not a type")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(39))
}

@(test)
body_bit_set_add_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nc: S\nmain :: proc() {\n\t_ = b + c;\n\t_ = b - c;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_bit_set_mul_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nc: S\nmain :: proc() {\n\t_ = b * c;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '*' is not allowed with bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(82))
	testing.expect_value(t, c.messages[0].primary.end, u64(82))
}

@(test)
body_bit_set_quo_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nc: S\nmain :: proc() {\n\t_ = b / c;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Operator '/' is not allowed with bit sets")
	testing.expect_value(t, c.messages[0].primary.start, u64(82))
	testing.expect_value(t, c.messages[0].primary.end, u64(82))
}

@(test)
body_bit_set_bitwise_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nc: S\nmain :: proc() {\n\t_ = b | c;\n\t_ = b & c;\n\t_ = b ~ c;\n\t_ = b &~ c;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_bit_set_shift_count_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nc: S\nmain :: proc() {\n\t_ = b << c;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shift amount 'c' must be an unsigned integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(85))
	testing.expect_value(t, c.messages[0].primary.end, u64(86))
}

@(test)
body_bit_set_shift_base_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nS :: bit_set[E]\nb: S\nmain :: proc() {\n\t_ = b << 1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shifted operand 'b' must be an integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(75))
	testing.expect_value(t, c.messages[0].primary.end, u64(76))
}

@(test)
body_compound_int_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := int{1};\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, int cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(42))
}

@(test)
body_compound_int_multi_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := int{1, 2};\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, int cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}

@(test)
body_compound_distinct_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct int\nmain :: proc() {\n\tx := D{1};\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, int cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(54))
	testing.expect_value(t, c.messages[0].primary.end, u64(58))
}

@(test)
body_compound_string_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts := string{\"a\"};\n\t_ = s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, string cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(47))
}

@(test)
body_compound_bool_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tb := bool{true};\n\t_ = b;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, bool cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(46))
}

@(test)
body_compound_enum_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nmain :: proc() {\n\tx := E{A};\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Invalid compound literal type 'E'")
	testing.expect_value(t, c.messages[0].primary.start, u64(55))
	testing.expect_value(t, c.messages[0].primary.end, u64(59))
}

@(test)
body_compound_empty_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := int{};\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_compound_enum_empty_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nE :: enum { A, B }\nmain :: proc() {\n\tx := E{};\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_compound_bare_type_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := int;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM016")
	testing.expect_value(t, c.messages[0].message, "Cannot assign a type 'int' to variable 'x'")
	testing.expect_value(t, c.messages[0].primary.start, u64(36))
	testing.expect_value(t, c.messages[0].primary.end, u64(39))
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\tThe type of the variable 'x' cannot be inferred as a type and does not have a default type")
}

@(test)
body_shift_float_typed_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ti: int\n\tf: f32\n\t_ = i << f;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Shift amount 'f' must be an unsigned integer")
	testing.expect_value(t, c.messages[0].primary.start, u64(56))
	testing.expect_value(t, c.messages[0].primary.end, u64(57))
}

@(test)
body_unary_set_neg_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: enum { X, Y }\nmain :: proc() {\n\ts: bit_set[A]\n\t_ = -s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Operator '-' is not allowed with 's'")
	testing.expect_value(t, c.messages[0].primary.start, u64(69))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_unary_set_pos_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: enum { X, Y }\nmain :: proc() {\n\ts: bit_set[A]\n\t_ = +s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM010")
	testing.expect_value(t, c.messages[0].message, "Operator '+' is not allowed with 's'")
	testing.expect_value(t, c.messages[0].primary.start, u64(69))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
	testing.expect_value(t, len(c.messages[0].notes), 0)
}

@(test)
body_mixed_set_add_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: enum { X, Y }\nB :: enum { P, Q }\nmain :: proc() {\n\ts: bit_set[A]\n\tt: bit_set[B]\n\t_ = s + t;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Mismatched types in binary expression 's + t' : 'bit_set[A]' vs 'bit_set[B]'")
	testing.expect_value(t, c.messages[0].primary.start, u64(105))
	testing.expect_value(t, c.messages[0].primary.end, u64(105))
}

@(test)
body_mixed_set_eq_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: enum { X, Y }\nB :: enum { P, Q }\nmain :: proc() {\n\ts: bit_set[A]\n\tt: bit_set[B]\n\t_ = s == t;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM009")
	testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Mismatched types 'bit_set[A]' and 'bit_set[B]'.")
	testing.expect_value(t, c.messages[0].primary.start, u64(103))
	testing.expect_value(t, c.messages[0].primary.end, u64(109))
}

@(test)
body_cstring_to_string_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: cstring\n\t_ = string(s);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_string_to_cstring_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx: string\n\t_ = cstring(x);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'x' as 'cstring' from 'string'")
	testing.expect_value(t, c.messages[0].primary.start, u64(54))
	testing.expect_value(t, c.messages[0].primary.end, u64(55))
}

@(test)
body_distinct_any_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct any\nmain :: proc() {\n\tx: D\n\t_ = x == nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM031")
	testing.expect_value(t, c.messages[0].message, "'distinct' cannot be applied to 'any'")
	testing.expect_value(t, c.messages[0].primary.start, u64(18))
	testing.expect_value(t, c.messages[0].primary.end, u64(30))
}

@(test)
body_distinct_typeid_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct typeid\nmain :: proc() {\n\tx: D\n\ty: D\n\t_ = x == y;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM031")
	testing.expect_value(t, c.messages[0].message, "'distinct' cannot be applied to 'typeid'")
	testing.expect_value(t, c.messages[0].primary.start, u64(18))
	testing.expect_value(t, c.messages[0].primary.end, u64(33))
}

@(test)
body_distinct_cstring_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct cstring\nmain :: proc() {\n\tx: D\n\t_ = x == \"lit\";\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_composite_keyed_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct { x, y: int }\nmain :: proc() {\n\t_ = S{ x = 1, y = 2 };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_composite_mixture_spans :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct { x, y: int }\nmain :: proc() {\n\t_ = S{ 1, y = 2 };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Mixture of 'field = value' and value elements in a literal is not allowed")
	testing.expect_value(t, c.messages[0].primary.start, u64(67))
	testing.expect_value(t, c.messages[0].primary.end, u64(72))
	testing.expect_value(t, c.messages[1].code, "SEM027")
	testing.expect_value(t, c.messages[1].message, "Too few values in structure literal, expected 2, got 1")
	testing.expect_value(t, c.messages[1].primary.start, u64(73))
	testing.expect_value(t, c.messages[1].primary.end, u64(73))
}

@(test)
body_any_pair_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\tt: typeid\n\t_ = any{ p, t };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_nil_pair_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = any{ nil, nil };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_empty_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = any{};\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_single_convert_few :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = any{ 1 };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'rawptr' from 'untyped integer', got 1")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(41))
	testing.expect_value(t, c.messages[1].code, "SEM027")
	testing.expect_value(t, c.messages[1].message, "Too few values in 'any' literal, expected 2, got 1")
	testing.expect_value(t, c.messages[1].primary.start, u64(42))
	testing.expect_value(t, c.messages[1].primary.end, u64(42))
}

@(test)
body_any_triple_convert_many :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = any{ 1, 2, 3 };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 3)
	testing.expect_value(t, c.messages[0].message, "Cannot convert '1' to 'rawptr' from 'untyped integer', got 1")
	testing.expect_value(t, c.messages[0].primary.start, u64(40))
	testing.expect_value(t, c.messages[0].primary.end, u64(41))
	testing.expect_value(t, c.messages[1].message, "Cannot convert '2' to 'typeid' from 'untyped integer', got 2")
	testing.expect_value(t, c.messages[1].primary.start, u64(43))
	testing.expect_value(t, c.messages[1].primary.end, u64(44))
	testing.expect_value(t, c.messages[2].message, "Too many values in 'any' literal, expected 2")
	testing.expect_value(t, c.messages[2].primary.start, u64(46))
	testing.expect_value(t, c.messages[2].primary.end, u64(47))
}

@(test)
body_any_keyed_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\tt: typeid\n\t_ = any{ data = p, id = t };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_any_mixture_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\tt: typeid\n\t_ = any{ p, id = t };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Mixture of 'field = value' and value elements in a 'any' literal is not allowed")
	testing.expect_value(t, c.messages[0].primary.start, u64(63))
	testing.expect_value(t, c.messages[0].primary.end, u64(69))
}

@(test)
body_any_unknown_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\tt: typeid\n\t_ = any{ foo = p, id = t };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Unknown field 'foo' in 'any' literal")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(67))
}

@(test)
body_any_duplicate_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\tq: ^int\n\t_ = any{ data = p, data = q };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Duplicate field 'data' in 'any' literal")
	testing.expect_value(t, c.messages[0].primary.start, u64(68))
	testing.expect_value(t, c.messages[0].primary.end, u64(76))
}

@(test)
body_any_assign_typeid :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\tx: int\n\t_ = any{ p, x };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Cannot assign value 'x' of type 'int' to 'typeid' in an 'any' literal")
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(61))
}

@(test)
body_cast_string_from_cstring_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: cstring\n\t_ = cast(string)s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cast_cstring_from_literal_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = cast(cstring)\"hi\";\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cast_numeric_cleans :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = cast(f32)1;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
	truth: check_case
	truth_result, truth_ok := check_source(t, &truth, "package main\nmain :: proc() {\n\t_ = cast(bool)true;\n}\n")
	if !truth_ok {
		return
	}
	testing.expect_value(t, truth_result.error, Check_Error.None)
	testing.expect_value(t, truth_result.diagnostics, 0)
	same: check_case
	same_result, same_ok := check_source(t, &same, "package main\nmain :: proc() {\n\ti: int\n\t_ = cast(int)i;\n}\n")
	if !same_ok {
		return
	}
	testing.expect_value(t, same_result.error, Check_Error.None)
	testing.expect_value(t, same_result.diagnostics, 0)
}

@(test)
body_cast_nil_pointer_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = cast(^int)nil;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_cast_string_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := cast(int)\"s\";\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast '\"s\"' as 'int' from 'untyped string'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\t'\"s\"' cannot be represented as the type 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(45))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
body_cast_fraction_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := cast(int)1.5;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast '1.5' as 'int' from 'untyped float'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\t3.0/2 cannot be represented without truncation/rounding as the type 'int'")
	testing.expect_value(t, c.messages[0].primary.start, u64(45))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
body_cast_bool_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := cast(bool)1;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast '1' as 'bool' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 1)
	testing.expect_value(t, c.messages[0].notes[0], "\t'1' cannot be represented as the type 'bool'")
	testing.expect_value(t, c.messages[0].primary.start, u64(46))
	testing.expect_value(t, c.messages[0].primary.end, u64(47))
}

@(test)
body_cast_overflow_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := cast(u8)300;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast '300' as 'u8' from 'untyped integer'")
	testing.expect_value(t, len(c.messages[0].notes), 2)
	testing.expect_value(t, c.messages[0].notes[0], "\t'300' cannot be represented as the type 'u8'")
	testing.expect_value(t, c.messages[0].notes[1], "\tThe maximum value that can be represented by 'u8' is '255'")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, c.messages[0].primary.end, u64(47))
}

@(test)
body_cast_cstring_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: string\n\tx := cast(cstring)s;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 's' as 'cstring' from 'string'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
	testing.expect_value(t, c.messages[0].primary.start, u64(60))
	testing.expect_value(t, c.messages[0].primary.end, u64(61))
}

@(test)
body_cast_nil_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := cast(int)nil;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'nil' as 'int' from 'untyped nil'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
	testing.expect_value(t, c.messages[0].primary.start, u64(45))
	testing.expect_value(t, c.messages[0].primary.end, u64(48))
}

@(test)
body_cast_undeclared_goal :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tx := cast(Foo)1;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "Undeclared name: Foo")
	testing.expect_value(t, c.messages[0].primary.start, u64(41))
	testing.expect_value(t, c.messages[0].primary.end, u64(44))
}

@(test)
body_transmute_sizes :: proc(t: ^testing.T) {
	clean: check_case
	clean_result, clean_ok := check_source(t, &clean, "package main\nmain :: proc() {\n\tw: i64\n\t_ = transmute(int)w;\n}\n")
	if !clean_ok {
		return
	}
	testing.expect_value(t, clean_result.error, Check_Error.None)
	testing.expect_value(t, clean_result.diagnostics, 0)
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ta: any\n\tx := transmute(int)a;\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM014")
	testing.expect_value(t, c.messages[0].message, "Cannot transmute 'a' to 'int', 16 vs 8 bytes")
	testing.expect_value(t, c.messages[0].primary.start, u64(58))
	testing.expect_value(t, c.messages[0].primary.end, u64(59))
	naked: check_case
	naked_result, naked_ok := check_source(t, &naked, "package main\nmain :: proc() {\n\tx := transmute(int)1;\n\t_ = x;\n}\n")
	if !naked_ok {
		return
	}
	testing.expect_value(t, naked_result.error, Check_Error.None)
	testing.expect_value(t, naked_result.diagnostics, 1)
	testing.expect_value(t, naked.messages[0].code, "SEM014")
	testing.expect_value(t, naked.messages[0].message, "Cannot transmute untyped expression: '1'")
	testing.expect_value(t, naked.messages[0].primary.start, u64(50))
	testing.expect_value(t, naked.messages[0].primary.end, u64(51))
}

@(test)
body_convert_any_string_reject :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ta: any\n\ts := string(a);\n\t_ = s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM013")
	testing.expect_value(t, c.messages[0].message, "Cannot cast 'a' as 'string' from 'any'")
	testing.expect_value(t, len(c.messages[0].notes), 0)
	testing.expect_value(t, c.messages[0].primary.start, u64(51))
	testing.expect_value(t, c.messages[0].primary.end, u64(52))
}

@(test)
body_cast_any_rejects :: proc(t: ^testing.T) {
	text: check_case
	text_result, text_ok := check_source(t, &text, "package main\nmain :: proc() {\n\ta: any\n\ts := cast(string)a;\n\t_ = s;\n}\n")
	if !text_ok {
		return
	}
	testing.expect_value(t, text_result.error, Check_Error.None)
	testing.expect_value(t, text_result.diagnostics, 1)
	testing.expect_value(t, text.messages[0].code, "SEM013")
	testing.expect_value(t, text.messages[0].message, "Cannot cast 'a' as 'string' from 'any'")
	testing.expect_value(t, len(text.messages[0].notes), 0)
	testing.expect_value(t, text.messages[0].primary.start, u64(56))
	testing.expect_value(t, text.messages[0].primary.end, u64(57))
	number: check_case
	number_result, number_ok := check_source(t, &number, "package main\nmain :: proc() {\n\ta: any\n\ts := cast(int)a;\n\t_ = s;\n}\n")
	if !number_ok {
		return
	}
	testing.expect_value(t, number_result.error, Check_Error.None)
	testing.expect_value(t, number_result.diagnostics, 1)
	testing.expect_value(t, number.messages[0].message, "Cannot cast 'a' as 'int' from 'any'")
	testing.expect_value(t, len(number.messages[0].notes), 0)
	testing.expect_value(t, number.messages[0].primary.start, u64(53))
	testing.expect_value(t, number.messages[0].primary.end, u64(54))
	pointed: check_case
	pointed_result, pointed_ok := check_source(t, &pointed, "package main\nmain :: proc() {\n\ta: any\n\ts := cast(^int)a;\n\t_ = s;\n}\n")
	if !pointed_ok {
		return
	}
	testing.expect_value(t, pointed_result.error, Check_Error.None)
	testing.expect_value(t, pointed_result.diagnostics, 1)
	testing.expect_value(t, pointed.messages[0].message, "Cannot cast 'a' as '^int' from 'any'")
	testing.expect_value(t, len(pointed.messages[0].notes), 0)
	testing.expect_value(t, pointed.messages[0].primary.start, u64(54))
	testing.expect_value(t, pointed.messages[0].primary.end, u64(55))
}

@(test)
body_cast_any_identity_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ta: any\n\t_ = cast(any)a;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
body_typeid_of_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tt := typeid_of(int);\n\t_ = t;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
	pair: check_case
	pair_result, pair_ok := check_source(t, &pair, "package main\nmain :: proc() {\n\tp: ^int\n\t_ = any{ p, typeid_of(int) };\n}\n")
	if !pair_ok {
		return
	}
	testing.expect_value(t, pair_result.error, Check_Error.None)
	testing.expect_value(t, pair_result.diagnostics, 0)
}

@(test)
body_type_of_clean_and_shadow :: proc(t: ^testing.T) {
	nested: check_case
	nested_result, nested_ok := check_source(t, &nested, "package main\nmain :: proc() {\n\tx := 1;\n\tn := size_of(type_of(x));\n\t_ = n;\n}\n")
	if !nested_ok {
		return
	}
	testing.expect_value(t, nested_result.error, Check_Error.None)
	testing.expect_value(t, nested_result.diagnostics, 0)
	typeid_nested: check_case
	typeid_nested_result, typeid_nested_ok := check_source(t, &typeid_nested, "package main\nmain :: proc() {\n\tx := 1;\n\tt := typeid_of(type_of(x));\n\t_ = t;\n}\n")
	if !typeid_nested_ok {
		return
	}
	testing.expect_value(t, typeid_nested_result.error, Check_Error.None)
	testing.expect_value(t, typeid_nested_result.diagnostics, 0)
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\ntype_of :: proc(x: int) -> int {\n\treturn x;\n}\nmain :: proc() {\n\ty := type_of(1);\n\t_ = y;\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
}

@(test)
body_type_of_operand_rejects :: proc(t: ^testing.T) {
	untyped: check_case
	untyped_result, untyped_ok := check_source(t, &untyped, "package main\nmain :: proc() {\n\tt := type_of(1);\n\t_ = t;\n}\n")
	if !untyped_ok {
		return
	}
	testing.expect_value(t, untyped_result.error, Check_Error.None)
	testing.expect_value(t, untyped_result.diagnostics, 1)
	testing.expect_value(t, untyped.messages[0].code, "SEM013")
	testing.expect_value(t, untyped.messages[0].message, "'type_of' of untyped integer cannot be determined")
	testing.expect_value(t, untyped.messages[0].primary.start, u64(44))
	testing.expect_value(t, untyped.messages[0].primary.end, u64(45))
	nil_value: check_case
	nil_result, nil_ok := check_source(t, &nil_value, "package main\nmain :: proc() {\n\tt := type_of(nil);\n\t_ = t;\n}\n")
	if !nil_ok {
		return
	}
	testing.expect_value(t, nil_result.error, Check_Error.None)
	testing.expect_value(t, nil_result.diagnostics, 1)
	testing.expect_value(t, nil_value.messages[0].message, "'type_of' of untyped nil cannot be determined")
	testing.expect_value(t, nil_value.messages[0].primary.start, u64(44))
	testing.expect_value(t, nil_value.messages[0].primary.end, u64(47))
	rune_value: check_case
	rune_result, rune_ok := check_source(t, &rune_value, "package main\nmain :: proc() {\n\tt := type_of('a');\n\t_ = t;\n}\n")
	if !rune_ok {
		return
	}
	testing.expect_value(t, rune_result.error, Check_Error.None)
	testing.expect_value(t, rune_result.diagnostics, 1)
	testing.expect_value(t, rune_value.messages[0].message, "'type_of' of untyped rune cannot be determined")
	testing.expect_value(t, rune_value.messages[0].primary.start, u64(44))
	testing.expect_value(t, rune_value.messages[0].primary.end, u64(47))
	type_operand: check_case
	type_result, type_ok := check_source(t, &type_operand, "package main\nmain :: proc() {\n\tt := type_of(int);\n\t_ = t;\n}\n")
	if !type_ok {
		return
	}
	testing.expect_value(t, type_result.error, Check_Error.None)
	testing.expect_value(t, type_result.diagnostics, 2)
	testing.expect_value(t, type_operand.messages[0].message, "Cannot assign a type 'int' to variable 't'")
	testing.expect_value(t, type_operand.messages[0].primary.start, u64(36))
	testing.expect_value(t, type_operand.messages[0].primary.end, u64(48))
	testing.expect_value(t, type_operand.messages[1].message, "'int' is not an expression but a type")
	testing.expect_value(t, type_operand.messages[1].primary.start, u64(44))
	testing.expect_value(t, type_operand.messages[1].primary.end, u64(47))
}

@(test)
body_type_of_arity_rejects :: proc(t: ^testing.T) {
	none: check_case
	none_result, none_ok := check_source(t, &none, "package main\nmain :: proc() {\n\tt := type_of();\n\t_ = t;\n}\n")
	if !none_ok {
		return
	}
	testing.expect_value(t, none_result.error, Check_Error.None)
	testing.expect_value(t, none_result.diagnostics, 1)
	testing.expect_value(t, none.messages[0].code, "SEM013")
	testing.expect_value(t, none.messages[0].message, "Too few arguments for 'type_of', expected 1, got 0")
	testing.expect_value(t, none.messages[0].primary.start, u64(44))
	testing.expect_value(t, none.messages[0].primary.end, u64(44))
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\tx := 1;\n\tt := type_of(value = x);\n\t_ = t;\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 1)
	testing.expect_value(t, named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, named.messages[0].primary.start, u64(45))
	testing.expect_value(t, named.messages[0].primary.end, u64(63))
	two: check_case
	two_result, two_ok := check_source(t, &two, "package main\nmain :: proc() {\n\tx := 1;\n\tt := type_of(x, x);\n\t_ = t;\n}\n")
	if !two_ok {
		return
	}
	testing.expect_value(t, two_result.error, Check_Error.None)
	testing.expect_value(t, two_result.diagnostics, 1)
	testing.expect_value(t, two.messages[0].message, "Too many arguments for 'type_of', expected 1, got 2")
	testing.expect_value(t, two.messages[0].primary.start, u64(57))
	testing.expect_value(t, two.messages[0].primary.end, u64(57))
}

@(test)
body_min_max_fold_clean :: proc(t: ^testing.T) {
	fold: check_case
	fold_result, fold_ok := check_source(t, &fold, "package main\nmain :: proc() {\n\tt := min(3, 1, 2);\n\t_ = t;\n}\n")
	if !fold_ok {
		return
	}
	testing.expect_value(t, fold_result.error, Check_Error.None)
	testing.expect_value(t, fold_result.diagnostics, 0)
	strings: check_case
	strings_result, strings_ok := check_source(t, &strings, "package main\nmain :: proc() {\n\tt := max(\"a\", \"c\", \"b\");\n\t_ = t;\n}\n")
	if !strings_ok {
		return
	}
	testing.expect_value(t, strings_result.error, Check_Error.None)
	testing.expect_value(t, strings_result.diagnostics, 0)
	clamp: check_case
	clamp_result, clamp_ok := check_source(t, &clamp, "package main\nmain :: proc() {\n\ta := clamp(5, 1, 10);\n\tb := clamp(0, 1.0, 10);\n\tc := clamp(15, 1, 10.5);\n\t_, _, _ = a, b, c;\n}\n")
	if !clamp_ok {
		return
	}
	testing.expect_value(t, clamp_result.error, Check_Error.None)
	testing.expect_value(t, clamp_result.diagnostics, 0)
	typed: check_case
	typed_result, typed_ok := check_source(t, &typed, "package main\nmain :: proc() {\n\tx: i32 = 3;\n\ty: i32 = 5;\n\tt := min(x, y, 7);\n\t_ = t;\n}\n")
	if !typed_ok {
		return
	}
	testing.expect_value(t, typed_result.error, Check_Error.None)
	testing.expect_value(t, typed_result.diagnostics, 0)
	runes: check_case
	runes_result, runes_ok := check_source(t, &runes, "package main\nmain :: proc() {\n\tt := min('b', 'a');\n\t_ = t;\n}\n")
	if !runes_ok {
		return
	}
	testing.expect_value(t, runes_result.error, Check_Error.None)
	testing.expect_value(t, runes_result.diagnostics, 0)
}

@(test)
body_min_max_typed_clean :: proc(t: ^testing.T) {
	floats: check_case
	floats_result, floats_ok := check_source(t, &floats, "package main\nmain :: proc() {\n\ta: f64 = 3;\n\tb: f64 = 5;\n\tt := max(a, b);\n\t_ = t;\n}\n")
	if !floats_ok {
		return
	}
	testing.expect_value(t, floats_result.error, Check_Error.None)
	testing.expect_value(t, floats_result.diagnostics, 0)
	leading: check_case
	leading_result, leading_ok := check_source(t, &leading, "package main\nmain :: proc() {\n\tb: i64 = 5;\n\tt := min(5, b);\n\t_ = t;\n}\n")
	if !leading_ok {
		return
	}
	testing.expect_value(t, leading_result.error, Check_Error.None)
	testing.expect_value(t, leading_result.diagnostics, 0)
	words: check_case
	words_result, words_ok := check_source(t, &words, "package main\nmain :: proc() {\n\ts := \"b\";\n\tt := min(s, \"a\");\n\t_ = t;\n}\n")
	if !words_ok {
		return
	}
	testing.expect_value(t, words_result.error, Check_Error.None)
	testing.expect_value(t, words_result.diagnostics, 0)
	enums: check_case
	enums_result, enums_ok := check_source(t, &enums, "package main\nE :: enum { A, B, C }\nmain :: proc() {\n\tx: E = .A;\n\ty: E = .B;\n\tt := min(x, y);\n\t_ = t;\n}\n")
	if !enums_ok {
		return
	}
	testing.expect_value(t, enums_result.error, Check_Error.None)
	testing.expect_value(t, enums_result.diagnostics, 0)
	nominal: check_case
	nominal_result, nominal_ok := check_source(t, &nominal, "package main\nD :: distinct int\nmain :: proc() {\n\tx: D = 1;\n\tt := min(x, 1);\n\t_ = t;\n}\n")
	if !nominal_ok {
		return
	}
	testing.expect_value(t, nominal_result.error, Check_Error.None)
	testing.expect_value(t, nominal_result.diagnostics, 0)
}

@(test)
body_min_max_ordered_rejects :: proc(t: ^testing.T) {
	bools: check_case
	bools_result, bools_ok := check_source(t, &bools, "package main\nmain :: proc() {\n\tt := min(true, false);\n\t_ = t;\n}\n")
	if !bools_ok {
		return
	}
	testing.expect_value(t, bools_result.error, Check_Error.None)
	testing.expect_value(t, bools_result.diagnostics, 1)
	testing.expect_value(t, bools.messages[0].code, "SEM009")
	testing.expect_value(t, bools.messages[0].message, "Expected an ordered numeric type to 'min', got 'untyped bool'")
	testing.expect_value(t, bools.messages[0].primary.start, u64(36))
	testing.expect_value(t, bools.messages[0].primary.end, u64(52))
	trailing: check_case
	trailing_result, trailing_ok := check_source(t, &trailing, "package main\nmain :: proc() {\n\tt := max(1, true);\n\t_ = t;\n}\n")
	if !trailing_ok {
		return
	}
	testing.expect_value(t, trailing_result.error, Check_Error.None)
	testing.expect_value(t, trailing_result.diagnostics, 1)
	testing.expect_value(t, trailing.messages[0].code, "SEM009")
	testing.expect_value(t, trailing.messages[0].message, "Expected an ordered numeric type to 'max', got 'untyped bool'")
	testing.expect_value(t, trailing.messages[0].primary.start, u64(43))
	testing.expect_value(t, trailing.messages[0].primary.end, u64(47))
	leading: check_case
	leading_result, leading_ok := check_source(t, &leading, "package main\nmain :: proc() {\n\tt := max(true, 1);\n\t_ = t;\n}\n")
	if !leading_ok {
		return
	}
	testing.expect_value(t, leading_result.error, Check_Error.None)
	testing.expect_value(t, leading_result.diagnostics, 1)
	testing.expect_value(t, leading.messages[0].code, "SEM009")
	testing.expect_value(t, leading.messages[0].message, "Expected an ordered numeric type to 'max', got 'untyped bool'")
	testing.expect_value(t, leading.messages[0].primary.start, u64(36))
	testing.expect_value(t, leading.messages[0].primary.end, u64(48))
	bounded: check_case
	bounded_result, bounded_ok := check_source(t, &bounded, "package main\nmain :: proc() {\n\tt := clamp(1, true, 2);\n\t_ = t;\n}\n")
	if !bounded_ok {
		return
	}
	testing.expect_value(t, bounded_result.error, Check_Error.None)
	testing.expect_value(t, bounded_result.diagnostics, 1)
	testing.expect_value(t, bounded.messages[0].code, "SEM009")
	testing.expect_value(t, bounded.messages[0].message, "Expected an ordered numeric or string type to 'clamp', got 'untyped bool'")
	testing.expect_value(t, bounded.messages[0].primary.start, u64(36))
	testing.expect_value(t, bounded.messages[0].primary.end, u64(53))
	pointer: check_case
	pointer_result, pointer_ok := check_source(t, &pointer, "package main\nmain :: proc() {\n\ta := 3;\n\tp := &a;\n\tt := min(p, 1);\n\t_ = t;\n}\n")
	if !pointer_ok {
		return
	}
	testing.expect_value(t, pointer_result.error, Check_Error.None)
	testing.expect_value(t, pointer_result.diagnostics, 1)
	testing.expect_value(t, pointer.messages[0].code, "SEM009")
	testing.expect_value(t, pointer.messages[0].message, "Expected an ordered numeric type to 'min', got '^int'")
	testing.expect_value(t, pointer.messages[0].primary.start, u64(55))
	testing.expect_value(t, pointer.messages[0].primary.end, u64(64))
}

@(test)
body_min_max_mismatch_rejects :: proc(t: ^testing.T) {
	narrow: check_case
	narrow_result, narrow_ok := check_source(t, &narrow, "package main\nmain :: proc() {\n\ta: i32 = 1;\n\tb: i64 = 2;\n\tt := min(a, b);\n\t_ = t;\n}\n")
	if !narrow_ok {
		return
	}
	testing.expect_value(t, narrow_result.error, Check_Error.None)
	testing.expect_value(t, narrow_result.diagnostics, 1)
	testing.expect_value(t, narrow.messages[0].code, "SEM009")
	testing.expect_value(t, narrow.messages[0].message, "Mismatched types to 'min', 'i32' vs 'i64'")
	testing.expect_value(t, narrow.messages[0].primary.start, u64(66))
	testing.expect_value(t, narrow.messages[0].primary.end, u64(67))
	sized: check_case
	sized_result, sized_ok := check_source(t, &sized, "package main\nmain :: proc() {\n\ta := 5;\n\tb: i64 = 7;\n\tt := min(a, b);\n\t_ = t;\n}\n")
	if !sized_ok {
		return
	}
	testing.expect_value(t, sized_result.error, Check_Error.None)
	testing.expect_value(t, sized_result.diagnostics, 1)
	testing.expect_value(t, sized.messages[0].code, "SEM009")
	testing.expect_value(t, sized.messages[0].message, "Mismatched types to 'min', 'int' vs 'i64'")
	testing.expect_value(t, sized.messages[0].primary.start, u64(62))
	testing.expect_value(t, sized.messages[0].primary.end, u64(63))
	third: check_case
	third_result, third_ok := check_source(t, &third, "package main\nmain :: proc() {\n\ta: i32 = 1;\n\tb: i32 = 2;\n\tc: i64 = 3;\n\tt := min(a, b, c);\n\t_ = t;\n}\n")
	if !third_ok {
		return
	}
	testing.expect_value(t, third_result.error, Check_Error.None)
	testing.expect_value(t, third_result.diagnostics, 1)
	testing.expect_value(t, third.messages[0].code, "SEM009")
	testing.expect_value(t, third.messages[0].message, "Mismatched types to 'min', 'i32' vs 'i64'")
	testing.expect_value(t, third.messages[0].primary.start, u64(82))
	testing.expect_value(t, third.messages[0].primary.end, u64(83))
	flipped: check_case
	flipped_result, flipped_ok := check_source(t, &flipped, "package main\nmain :: proc() {\n\ta: i32 = 1;\n\tb: i64 = 2;\n\tt := max(b, a);\n\t_ = t;\n}\n")
	if !flipped_ok {
		return
	}
	testing.expect_value(t, flipped_result.error, Check_Error.None)
	testing.expect_value(t, flipped_result.diagnostics, 1)
	testing.expect_value(t, flipped.messages[0].code, "SEM009")
	testing.expect_value(t, flipped.messages[0].message, "Mismatched types to 'max', 'i64' vs 'i32'")
	testing.expect_value(t, flipped.messages[0].primary.start, u64(66))
	testing.expect_value(t, flipped.messages[0].primary.end, u64(67))
}

@(test)
body_min_max_arity_rejects :: proc(t: ^testing.T) {
	none: check_case
	none_result, none_ok := check_source(t, &none, "package main\nmain :: proc() {\n\tt := min();\n\t_ = t;\n}\n")
	if !none_ok {
		return
	}
	testing.expect_value(t, none_result.error, Check_Error.None)
	testing.expect_value(t, none_result.diagnostics, 1)
	testing.expect_value(t, none.messages[0].code, "SEM013")
	testing.expect_value(t, none.messages[0].message, "Too few arguments for 'min', expected 1, got 0")
	testing.expect_value(t, none.messages[0].primary.start, u64(40))
	testing.expect_value(t, none.messages[0].primary.end, u64(40))
	single: check_case
	single_result, single_ok := check_source(t, &single, "package main\nmain :: proc() {\n\tt := min(1);\n\t_ = t;\n}\n")
	if !single_ok {
		return
	}
	testing.expect_value(t, single_result.error, Check_Error.None)
	testing.expect_value(t, single_result.diagnostics, 1)
	testing.expect_value(t, single.messages[0].code, "SEM013")
	testing.expect_value(t, single.messages[0].message, "Too few arguments for 'min', two or more are required")
	testing.expect_value(t, single.messages[0].primary.start, u64(36))
	testing.expect_value(t, single.messages[0].primary.end, u64(42))
	short: check_case
	short_result, short_ok := check_source(t, &short, "package main\nmain :: proc() {\n\tt := clamp(1, 2);\n\t_ = t;\n}\n")
	if !short_ok {
		return
	}
	testing.expect_value(t, short_result.error, Check_Error.None)
	testing.expect_value(t, short_result.diagnostics, 1)
	testing.expect_value(t, short.messages[0].code, "SEM013")
	testing.expect_value(t, short.messages[0].message, "Too few arguments for 'clamp', expected 3, got 2")
	testing.expect_value(t, short.messages[0].primary.start, u64(46))
	testing.expect_value(t, short.messages[0].primary.end, u64(46))
	abs_none: check_case
	abs_none_result, abs_none_ok := check_source(t, &abs_none, "package main\nmain :: proc() {\n\tt := abs();\n\t_ = t;\n}\n")
	if !abs_none_ok {
		return
	}
	testing.expect_value(t, abs_none_result.error, Check_Error.None)
	testing.expect_value(t, abs_none_result.diagnostics, 1)
	testing.expect_value(t, abs_none.messages[0].code, "SEM013")
	testing.expect_value(t, abs_none.messages[0].message, "Too few arguments for 'abs', expected 1, got 0")
	testing.expect_value(t, abs_none.messages[0].primary.start, u64(40))
	testing.expect_value(t, abs_none.messages[0].primary.end, u64(40))
	abs_many: check_case
	abs_many_result, abs_many_ok := check_source(t, &abs_many, "package main\nmain :: proc() {\n\tt := abs(1, 2);\n\t_ = t;\n}\n")
	if !abs_many_ok {
		return
	}
	testing.expect_value(t, abs_many_result.error, Check_Error.None)
	testing.expect_value(t, abs_many_result.diagnostics, 1)
	testing.expect_value(t, abs_many.messages[0].code, "SEM013")
	testing.expect_value(t, abs_many.messages[0].message, "Too many arguments for 'abs', expected 1, got 2")
	testing.expect_value(t, abs_many.messages[0].primary.start, u64(44))
	testing.expect_value(t, abs_many.messages[0].primary.end, u64(44))
}

@(test)
body_min_max_named_arity_rejects :: proc(t: ^testing.T) {
	max_single: check_case
	max_single_result, max_single_ok := check_source(t, &max_single, "package main\nmain :: proc() {\n\tt := max(1);\n\t_ = t;\n}\n")
	if !max_single_ok {
		return
	}
	testing.expect_value(t, max_single_result.error, Check_Error.None)
	testing.expect_value(t, max_single_result.diagnostics, 1)
	testing.expect_value(t, max_single.messages[0].code, "SEM013")
	testing.expect_value(t, max_single.messages[0].message, "Too few arguments for 'max', two or more are required")
	testing.expect_value(t, max_single.messages[0].primary.start, u64(36))
	testing.expect_value(t, max_single.messages[0].primary.end, u64(42))
	clamp_none: check_case
	clamp_none_result, clamp_none_ok := check_source(t, &clamp_none, "package main\nmain :: proc() {\n\tt := clamp();\n\t_ = t;\n}\n")
	if !clamp_none_ok {
		return
	}
	testing.expect_value(t, clamp_none_result.error, Check_Error.None)
	testing.expect_value(t, clamp_none_result.diagnostics, 1)
	testing.expect_value(t, clamp_none.messages[0].code, "SEM013")
	testing.expect_value(t, clamp_none.messages[0].message, "Too few arguments for 'clamp', expected 3, got 0")
	testing.expect_value(t, clamp_none.messages[0].primary.start, u64(42))
	testing.expect_value(t, clamp_none.messages[0].primary.end, u64(42))
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\tt := min(x = 1, y = 2);\n\t_ = t;\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 1)
	testing.expect_value(t, named.messages[0].code, "SEM013")
	testing.expect_value(t, named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, named.messages[0].primary.start, u64(36))
	testing.expect_value(t, named.messages[0].primary.end, u64(53))
	single_named: check_case
	single_named_result, single_named_ok := check_source(t, &single_named, "package main\nmain :: proc() {\n\tt := min(x = 1);\n\t_ = t;\n}\n")
	if !single_named_ok {
		return
	}
	testing.expect_value(t, single_named_result.error, Check_Error.None)
	testing.expect_value(t, single_named_result.diagnostics, 1)
	testing.expect_value(t, single_named.messages[0].code, "SEM013")
	testing.expect_value(t, single_named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, single_named.messages[0].primary.start, u64(36))
	testing.expect_value(t, single_named.messages[0].primary.end, u64(46))
	mixed: check_case
	mixed_result, mixed_ok := check_source(t, &mixed, "package main\nmain :: proc() {\n\tt := max(1, y = 2);\n\t_ = t;\n}\n")
	if !mixed_ok {
		return
	}
	testing.expect_value(t, mixed_result.error, Check_Error.None)
	testing.expect_value(t, mixed_result.diagnostics, 1)
	testing.expect_value(t, mixed.messages[0].code, "SEM013")
	testing.expect_value(t, mixed.messages[0].message, "Mixture of 'field = value' and value elements in a builtin call is not allowed")
	testing.expect_value(t, mixed.messages[0].primary.start, u64(43))
	testing.expect_value(t, mixed.messages[0].primary.end, u64(48))
}

@(test)
body_min_max_convert_rejects :: proc(t: ^testing.T) {
	fraction: check_case
	fraction_result, fraction_ok := check_source(t, &fraction, "package main\nmain :: proc() {\n\ta := 5;\n\ty: int = min(2.5, a);\n}\n")
	if !fraction_ok {
		return
	}
	testing.expect_value(t, fraction_result.error, Check_Error.None)
	testing.expect_value(t, fraction_result.diagnostics, 1)
	testing.expect_value(t, fraction.messages[0].code, "SEM009")
	testing.expect_value(t, fraction.messages[0].message, "'2.5' truncated to 'int', got 5.0/2")
	testing.expect_value(t, fraction.messages[0].primary.start, u64(53))
	testing.expect_value(t, fraction.messages[0].primary.end, u64(56))
	wide: check_case
	wide_result, wide_ok := check_source(t, &wide, "package main\nmain :: proc() {\n\tv: i8 = 1;\n\tt := min(v, 300);\n\t_ = t;\n}\n")
	if !wide_ok {
		return
	}
	testing.expect_value(t, wide_result.error, Check_Error.None)
	testing.expect_value(t, wide_result.diagnostics, 1)
	testing.expect_value(t, wide.messages[0].code, "SEM009")
	testing.expect_value(t, wide.messages[0].message, "Cannot convert numeric value '300' from '300' to 'i8' from 'untyped integer'")
	testing.expect_value(t, wide.messages[0].notes[0], "\tThe maximum value that can be represented by 'i8' is '127'")
	testing.expect_value(t, wide.messages[0].primary.start, u64(55))
	testing.expect_value(t, wide.messages[0].primary.end, u64(58))
	words: check_case
	words_result, words_ok := check_source(t, &words, "package main\nmain :: proc() {\n\ta := 3;\n\tt := min(a, \"s\");\n\t_ = t;\n}\n")
	if !words_ok {
		return
	}
	testing.expect_value(t, words_result.error, Check_Error.None)
	testing.expect_value(t, words_result.diagnostics, 1)
	testing.expect_value(t, words.messages[0].code, "SEM009")
	testing.expect_value(t, words.messages[0].message, "Cannot convert '\"s\"' to 'int' from 'untyped string', got \"s\"")
	testing.expect_value(t, words.messages[0].primary.start, u64(52))
	testing.expect_value(t, words.messages[0].primary.end, u64(55))
	goal_words: check_case
	goal_words_result, goal_words_ok := check_source(t, &goal_words, "package main\nmain :: proc() {\n\tsv := \"s\";\n\tt := min(sv, 5);\n\t_ = t;\n}\n")
	if !goal_words_ok {
		return
	}
	testing.expect_value(t, goal_words_result.error, Check_Error.None)
	testing.expect_value(t, goal_words_result.diagnostics, 1)
	testing.expect_value(t, goal_words.messages[0].code, "SEM009")
	testing.expect_value(t, goal_words.messages[0].message, "Cannot convert '5' to 'string' from 'untyped integer', got 5")
	testing.expect_value(t, goal_words.messages[0].primary.start, u64(56))
	testing.expect_value(t, goal_words.messages[0].primary.end, u64(57))
	variants: check_case
	variants_result, variants_ok := check_source(t, &variants, "package main\nE :: enum { A, B, C }\nmain :: proc() {\n\tx: E = .A;\n\tt := min(x, 1);\n\t_ = t;\n}\n")
	if !variants_ok {
		return
	}
	testing.expect_value(t, variants_result.error, Check_Error.None)
	testing.expect_value(t, variants_result.diagnostics, 1)
	testing.expect_value(t, variants.messages[0].code, "SEM009")
	testing.expect_value(t, variants.messages[0].message, "Cannot convert untyped value '1' to 'E' from 'untyped integer'")
	testing.expect_value(t, variants.messages[0].primary.start, u64(77))
	testing.expect_value(t, variants.messages[0].primary.end, u64(78))
}

@(test)
body_min_max_invalid_operands :: proc(t: ^testing.T) {
	zero: check_case
	zero_result, zero_ok := check_source(t, &zero, "package main\nE :: enum { A, B, C }\nmain :: proc() {\n\tx: E = .A;\n\tt := min(x, 0);\n\t_ = t;\n}\n")
	if !zero_ok {
		return
	}
	testing.expect_value(t, zero_result.error, Check_Error.None)
	testing.expect_value(t, zero_result.diagnostics, 1)
	testing.expect_value(t, zero.messages[0].code, "SEM009")
	testing.expect_value(t, zero.messages[0].message, "Cannot convert untyped value '0' to 'E' from 'untyped integer' - Did you want 'nil'?")
	testing.expect_value(t, zero.messages[0].primary.start, u64(77))
	testing.expect_value(t, zero.messages[0].primary.end, u64(78))
	leading: check_case
	leading_result, leading_ok := check_source(t, &leading, "package main\nmain :: proc() {\n\tt := min(undefined_var, true);\n\t_ = t;\n}\n")
	if !leading_ok {
		return
	}
	testing.expect_value(t, leading_result.error, Check_Error.None)
	testing.expect_value(t, leading_result.diagnostics, 2)
	testing.expect_value(t, leading.messages[0].code, "SEM009")
	testing.expect_value(t, leading.messages[0].message, "Expected an ordered numeric type to 'min', got 'invalid type'")
	testing.expect_value(t, leading.messages[0].primary.start, u64(36))
	testing.expect_value(t, leading.messages[0].primary.end, u64(60))
	testing.expect_value(t, leading.messages[1].message, "Undeclared name: undefined_var")
	testing.expect_value(t, leading.messages[1].primary.start, u64(40))
	testing.expect_value(t, leading.messages[1].primary.end, u64(53))
	trailing: check_case
	trailing_result, trailing_ok := check_source(t, &trailing, "package main\nmain :: proc() {\n\tt := min(1, undefined_var);\n\t_ = t;\n}\n")
	if !trailing_ok {
		return
	}
	testing.expect_value(t, trailing_result.error, Check_Error.None)
	testing.expect_value(t, trailing_result.diagnostics, 1)
	testing.expect_value(t, trailing.messages[0].message, "Undeclared name: undefined_var")
	testing.expect_value(t, trailing.messages[0].primary.start, u64(43))
	testing.expect_value(t, trailing.messages[0].primary.end, u64(56))
	bounded: check_case
	bounded_result, bounded_ok := check_source(t, &bounded, "package main\nmain :: proc() {\n\tt := clamp(undefined_var, 1, 2);\n\t_ = t;\n}\n")
	if !bounded_ok {
		return
	}
	testing.expect_value(t, bounded_result.error, Check_Error.None)
	testing.expect_value(t, bounded_result.diagnostics, 2)
	testing.expect_value(t, bounded.messages[0].code, "SEM009")
	testing.expect_value(t, bounded.messages[0].message, "Expected an ordered numeric or string type to 'clamp', got 'invalid type'")
	testing.expect_value(t, bounded.messages[0].primary.start, u64(36))
	testing.expect_value(t, bounded.messages[0].primary.end, u64(62))
	testing.expect_value(t, bounded.messages[1].message, "Undeclared name: undefined_var")
	testing.expect_value(t, bounded.messages[1].primary.start, u64(42))
	testing.expect_value(t, bounded.messages[1].primary.end, u64(55))
	sandwich: check_case
	sandwich_result, sandwich_ok := check_source(t, &sandwich, "package main\nmain :: proc() {\n\tv: i8 = 1;\n\tt := min(v, 300, undefined_var);\n\t_ = t;\n}\n")
	if !sandwich_ok {
		return
	}
	testing.expect_value(t, sandwich_result.error, Check_Error.None)
	testing.expect_value(t, sandwich_result.diagnostics, 1)
	testing.expect_value(t, sandwich.messages[0].message, "Undeclared name: undefined_var")
}

@(test)
body_abs_fold_clean :: proc(t: ^testing.T) {
	negative: check_case
	negative_result, negative_ok := check_source(t, &negative, "package main\nmain :: proc() {\n\ty: uint = abs(-5);\n}\n")
	if !negative_ok {
		return
	}
	testing.expect_value(t, negative_result.error, Check_Error.None)
	testing.expect_value(t, negative_result.diagnostics, 0)
	fraction: check_case
	fraction_result, fraction_ok := check_source(t, &fraction, "package main\nmain :: proc() {\n\ty: f64 = abs(-5.5);\n}\n")
	if !fraction_ok {
		return
	}
	testing.expect_value(t, fraction_result.error, Check_Error.None)
	testing.expect_value(t, fraction_result.diagnostics, 0)
	variable: check_case
	variable_result, variable_ok := check_source(t, &variable, "package main\nmain :: proc() {\n\tn := -5;\n\ty: int = abs(n);\n\t_ = y;\n}\n")
	if !variable_ok {
		return
	}
	testing.expect_value(t, variable_result.error, Check_Error.None)
	testing.expect_value(t, variable_result.diagnostics, 0)
	rune_value: check_case
	rune_result, rune_ok := check_source(t, &rune_value, "package main\nmain :: proc() {\n\ty: int = abs('a');\n}\n")
	if !rune_ok {
		return
	}
	testing.expect_value(t, rune_result.error, Check_Error.None)
	testing.expect_value(t, rune_result.diagnostics, 0)
	narrow: check_case
	narrow_result, narrow_ok := check_source(t, &narrow, "package main\nmain :: proc() {\n\ta: i32 = -5;\n\tt := abs(a);\n\t_ = t;\n}\n")
	if !narrow_ok {
		return
	}
	testing.expect_value(t, narrow_result.error, Check_Error.None)
	testing.expect_value(t, narrow_result.diagnostics, 0)
}

@(test)
body_abs_rejects :: proc(t: ^testing.T) {
	truth: check_case
	truth_result, truth_ok := check_source(t, &truth, "package main\nmain :: proc() {\n\tt := abs(true);\n}\n")
	if !truth_ok {
		return
	}
	testing.expect_value(t, truth_result.error, Check_Error.None)
	testing.expect_value(t, truth_result.diagnostics, 1)
	testing.expect_value(t, truth.messages[0].code, "SEM009")
	testing.expect_value(t, truth.messages[0].message, "Expected a numeric type to 'abs', got 'untyped bool'")
	testing.expect_value(t, truth.messages[0].primary.start, u64(36))
	testing.expect_value(t, truth.messages[0].primary.end, u64(45))
	overflow: check_case
	overflow_result, overflow_ok := check_source(t, &overflow, "package main\nX : i8 : -128\nmain :: proc() {\n\tt := abs(X);\n\t_ = t;\n}\n")
	if !overflow_ok {
		return
	}
	testing.expect_value(t, overflow_result.error, Check_Error.None)
	testing.expect_value(t, overflow_result.diagnostics, 1)
	testing.expect_value(t, overflow.messages[0].code, "SEM009")
	testing.expect_value(t, overflow.messages[0].message, "Numeric value '128' from 'abs(X)' cannot be represented by 'i8'")
	testing.expect_value(t, overflow.messages[0].notes[0], "\tThe maximum value that can be represented by 'i8' is '127'")
	testing.expect_value(t, overflow.messages[0].primary.start, u64(50))
	testing.expect_value(t, overflow.messages[0].primary.end, u64(56))
	pointer: check_case
	pointer_result, pointer_ok := check_source(t, &pointer, "package main\nmain :: proc() {\n\ta := 3;\n\tp := &a;\n\tt := abs(p);\n\t_ = t;\n}\n")
	if !pointer_ok {
		return
	}
	testing.expect_value(t, pointer_result.error, Check_Error.None)
	testing.expect_value(t, pointer_result.diagnostics, 1)
	testing.expect_value(t, pointer.messages[0].code, "SEM009")
	testing.expect_value(t, pointer.messages[0].message, "Expected a numeric type to 'abs', got '^int'")
	testing.expect_value(t, pointer.messages[0].primary.start, u64(55))
	testing.expect_value(t, pointer.messages[0].primary.end, u64(61))
	words: check_case
	words_result, words_ok := check_source(t, &words, "package main\nmain :: proc() {\n\tt := abs(\"s\");\n}\n")
	if !words_ok {
		return
	}
	testing.expect_value(t, words_result.error, Check_Error.None)
	testing.expect_value(t, words_result.diagnostics, 1)
	testing.expect_value(t, words.messages[0].code, "SEM009")
	testing.expect_value(t, words.messages[0].message, "Expected a numeric type to 'abs', got 'untyped string'")
	testing.expect_value(t, words.messages[0].primary.start, u64(36))
	testing.expect_value(t, words.messages[0].primary.end, u64(44))
	variants: check_case
	variants_result, variants_ok := check_source(t, &variants, "package main\nE :: enum { A, B, C }\nmain :: proc() {\n\tt := abs(E.A);\n\t_ = t;\n}\n")
	if !variants_ok {
		return
	}
	testing.expect_value(t, variants_result.error, Check_Error.None)
	testing.expect_value(t, variants_result.diagnostics, 0)
}

@(test)
body_typeid_of_rejects :: proc(t: ^testing.T) {
	valued: check_case
	valued_result, valued_ok := check_source(t, &valued, "package main\nmain :: proc() {\n\tx: int\n\tt := typeid_of(x);\n\t_ = t;\n}\n")
	if !valued_ok {
		return
	}
	testing.expect_value(t, valued_result.error, Check_Error.None)
	testing.expect_value(t, valued_result.diagnostics, 1)
	testing.expect_value(t, valued.messages[0].code, "SEM013")
	testing.expect_value(t, valued.messages[0].message, "Expected a type for 'typeid_of'")
	testing.expect_value(t, valued.messages[0].primary.start, u64(54))
	testing.expect_value(t, valued.messages[0].primary.end, u64(55))
	plain: check_case
	plain_result, plain_ok := check_source(t, &plain, "package main\nmain :: proc() {\n\tt := typeid_of(1);\n\t_ = t;\n}\n")
	if !plain_ok {
		return
	}
	testing.expect_value(t, plain_result.error, Check_Error.None)
	testing.expect_value(t, plain_result.diagnostics, 1)
	testing.expect_value(t, plain.messages[0].message, "Expected a type for 'typeid_of'")
	testing.expect_value(t, plain.messages[0].primary.start, u64(46))
	testing.expect_value(t, plain.messages[0].primary.end, u64(47))
	missed: check_case
	missed_result, missed_ok := check_source(t, &missed, "package main\nmain :: proc() {\n\tt := typeid_of(Foo);\n\t_ = t;\n}\n")
	if !missed_ok {
		return
	}
	testing.expect_value(t, missed_result.error, Check_Error.None)
	testing.expect_value(t, missed_result.diagnostics, 1)
	testing.expect_value(t, missed.messages[0].code, "SEM025")
	testing.expect_value(t, missed.messages[0].message, "Undeclared name: Foo")
	testing.expect_value(t, missed.messages[0].primary.start, u64(46))
	testing.expect_value(t, missed.messages[0].primary.end, u64(49))
	few: check_case
	few_result, few_ok := check_source(t, &few, "package main\nmain :: proc() {\n\tt := typeid_of();\n\t_ = t;\n}\n")
	if !few_ok {
		return
	}
	testing.expect_value(t, few_result.error, Check_Error.None)
	testing.expect_value(t, few_result.diagnostics, 1)
	testing.expect_value(t, few.messages[0].code, "SEM013")
	testing.expect_value(t, few.messages[0].message, "Too few arguments for 'typeid_of', expected 1, got 0")
	testing.expect_value(t, few.messages[0].primary.start, u64(46))
	testing.expect_value(t, few.messages[0].primary.end, u64(46))
	many: check_case
	many_result, many_ok := check_source(t, &many, "package main\nmain :: proc() {\n\tt := typeid_of(int, int);\n\t_ = t;\n}\n")
	if !many_ok {
		return
	}
	testing.expect_value(t, many_result.error, Check_Error.None)
	testing.expect_value(t, many_result.diagnostics, 1)
	testing.expect_value(t, many.messages[0].code, "SEM013")
	testing.expect_value(t, many.messages[0].message, "Too many arguments for 'typeid_of', expected 1, got 2")
	testing.expect_value(t, many.messages[0].primary.start, u64(54))
	testing.expect_value(t, many.messages[0].primary.end, u64(54))
}

@(test)
body_assertion_clean :: proc(t: ^testing.T) {
	one: check_case
	one_result, one_ok := check_source(t, &one, "package main\nmain :: proc() {\n\tassert(true);\n}\n")
	if !one_ok {
		return
	}
	testing.expect_value(t, one_result.error, Check_Error.None)
	testing.expect_value(t, one_result.diagnostics, 0)
	two: check_case
	two_result, two_ok := check_source(t, &two, "package main\nmain :: proc() {\n\tassert(true, \"hi\");\n}\n")
	if !two_ok {
		return
	}
	testing.expect_value(t, two_result.error, Check_Error.None)
	testing.expect_value(t, two_result.diagnostics, 0)
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\tassert(condition = true, message = \"hi\");\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 0)
	panic_call: check_case
	panic_result, panic_ok := check_source(t, &panic_call, "package main\nmain :: proc() {\n\tpanic(\"e\");\n}\n")
	if !panic_ok {
		return
	}
	testing.expect_value(t, panic_result.error, Check_Error.None)
	testing.expect_value(t, panic_result.diagnostics, 0)
	panic_named: check_case
	panic_named_result, panic_named_ok := check_source(t, &panic_named, "package main\nmain :: proc() {\n\tpanic(message = \"e\");\n}\n")
	if !panic_named_ok {
		return
	}
	testing.expect_value(t, panic_named_result.error, Check_Error.None)
	testing.expect_value(t, panic_named_result.diagnostics, 0)
	unreach: check_case
	unreach_result, unreach_ok := check_source(t, &unreach, "package main\nmain :: proc() {\n\tunreachable();\n}\n")
	if !unreach_ok {
		return
	}
	testing.expect_value(t, unreach_result.error, Check_Error.None)
	testing.expect_value(t, unreach_result.diagnostics, 0)
}

@(test)
body_assertion_shadow_clean :: proc(t: ^testing.T) {
	// A shadowing file-level declaration wins over the builtin:
	// the call checks as an ordinary procedure call.
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\nassert :: proc(x: int) {\n\t_ = x;\n}\nmain :: proc() {\n\tassert(1);\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
	deferred: check_case
	deferred_result, deferred_ok := check_source(t, &deferred, "package main\nmain :: proc() {\n\tdefer panic(\"e\");\n}\n")
	if !deferred_ok {
		return
	}
	testing.expect_value(t, deferred_result.error, Check_Error.None)
	testing.expect_value(t, deferred_result.diagnostics, 0)
}

@(test)
body_assertion_arity :: proc(t: ^testing.T) {
	missing: check_case
	missing_result, missing_ok := check_source(t, &missing, "package main\nmain :: proc() {\n\tassert();\n}\n")
	if !missing_ok {
		return
	}
	testing.expect_value(t, missing_result.error, Check_Error.None)
	testing.expect_value(t, missing_result.diagnostics, 1)
	testing.expect_value(t, missing.messages[0].code, "SEM015")
	testing.expect_value(t, missing.messages[0].message, "Parameter 'condition' of type 'bool' is missing in procedure call")
	testing.expect_value(t, missing.messages[0].primary.start, u64(31))
	testing.expect_value(t, missing.messages[0].primary.end, u64(39))
	many: check_case
	many_result, many_ok := check_source(t, &many, "package main\nmain :: proc() {\n\tassert(true, \"x\", 1, 2);\n}\n")
	if !many_ok {
		return
	}
	testing.expect_value(t, many_result.error, Check_Error.None)
	testing.expect_value(t, many_result.diagnostics, 1)
	testing.expect_value(t, many.messages[0].code, "SEM015")
	testing.expect_value(t, many.messages[0].message, "Too many arguments for 'assert', expected 1..=3 arguments, got 4")
	testing.expect_value(t, many.messages[0].primary.start, u64(31))
	testing.expect_value(t, many.messages[0].primary.end, u64(54))
	panic_many: check_case
	panic_many_result, panic_many_ok := check_source(t, &panic_many, "package main\nmain :: proc() {\n\tpanic(\"a\", \"b\", \"c\", 1);\n}\n")
	if !panic_many_ok {
		return
	}
	testing.expect_value(t, panic_many_result.error, Check_Error.None)
	testing.expect_value(t, panic_many_result.diagnostics, 1)
	testing.expect_value(t, panic_many.messages[0].code, "SEM015")
	testing.expect_value(t, panic_many.messages[0].message, "Too many arguments for 'panic', expected 1..=2 arguments, got 4")
	testing.expect_value(t, panic_many.messages[0].primary.start, u64(31))
	testing.expect_value(t, panic_many.messages[0].primary.end, u64(54))
	unreach: check_case
	unreach_result, unreach_ok := check_source(t, &unreach, "package main\nmain :: proc() {\n\tunreachable(1);\n}\n")
	if !unreach_ok {
		return
	}
	testing.expect_value(t, unreach_result.error, Check_Error.None)
	testing.expect_value(t, unreach_result.diagnostics, 2)
	testing.expect_value(t, unreach.messages[0].code, "SEM032")
	testing.expect_value(t, unreach.messages[0].message, "'unreachable' requires that its results must be handled")
	testing.expect_value(t, unreach.messages[0].primary.start, u64(31))
	testing.expect_value(t, unreach.messages[0].primary.end, u64(45))
	testing.expect_value(t, unreach.messages[1].code, "SEM015")
	testing.expect_value(t, unreach.messages[1].message, "Too many arguments for 'unreachable', expected 0, got 1")
	testing.expect_value(t, unreach.messages[1].primary.start, u64(44))
	testing.expect_value(t, unreach.messages[1].primary.end, u64(44))
}

@(test)
body_ensure_clean_arity_and_shadow :: proc(t: ^testing.T) {
	one: check_case
	one_result, one_ok := check_source(t, &one, "package main\nmain :: proc() {\n\tensure(true);\n}\n")
	if !one_ok {
		return
	}
	testing.expect_value(t, one_result.error, Check_Error.None)
	testing.expect_value(t, one_result.diagnostics, 0)
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\tensure(condition = true, message = \"m\");\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 0)
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\nensure :: proc(b: bool) {\n\t_ = b;\n}\nmain :: proc() {\n\tensure(true);\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
	missing: check_case
	missing_result, missing_ok := check_source(t, &missing, "package main\nmain :: proc() {\n\tensure();\n}\n")
	if !missing_ok {
		return
	}
	testing.expect_value(t, missing_result.error, Check_Error.None)
	testing.expect_value(t, missing_result.diagnostics, 1)
	testing.expect_value(t, missing.messages[0].code, "SEM015")
	testing.expect_value(t, missing.messages[0].message, "Parameter 'condition' of type 'bool' is missing in procedure call")
	testing.expect_value(t, missing.messages[0].primary.start, u64(31))
	testing.expect_value(t, missing.messages[0].primary.end, u64(39))
	many: check_case
	many_result, many_ok := check_source(t, &many, "package main\nmain :: proc() {\n\tensure(true, \"a\", \"b\", \"c\", \"d\");\n}\n")
	if !many_ok {
		return
	}
	testing.expect_value(t, many_result.error, Check_Error.None)
	testing.expect_value(t, many_result.diagnostics, 1)
	testing.expect_value(t, many.messages[0].code, "SEM015")
	testing.expect_value(t, many.messages[0].message, "Too many arguments for 'ensure', expected 1..=3 arguments, got 5")
	testing.expect_value(t, many.messages[0].primary.start, u64(31))
	testing.expect_value(t, many.messages[0].primary.end, u64(63))
}

@(test)
body_ensure_completion_and_value :: proc(t: ^testing.T) {
	// `ensure` never diverges: following statements stay clean.
	soft: check_case
	soft_result, soft_ok := check_source(t, &soft, "package main\nfoo :: proc() -> int {\n\tensure(false);\n\treturn 1;\n}\nmain :: proc() {\n\t_ = foo();\n}\n")
	if !soft_ok {
		return
	}
	testing.expect_value(t, soft_result.error, Check_Error.None)
	testing.expect_value(t, soft_result.diagnostics, 0)
	valued: check_case
	valued_result, valued_ok := check_source(t, &valued, "package main\nmain :: proc() {\n\tx := ensure(true);\n\t_ = x;\n}\n")
	if !valued_ok {
		return
	}
	testing.expect_value(t, valued_result.error, Check_Error.None)
	testing.expect_value(t, valued_result.diagnostics, 1)
	testing.expect_value(t, valued.messages[0].code, "SEM015")
	testing.expect_value(t, valued.messages[0].message, "'ensure(true)' call does not return a value and cannot be used as a value")
	testing.expect_value(t, valued.messages[0].primary.start, u64(36))
	testing.expect_value(t, valued.messages[0].primary.end, u64(48))
}

@(test)
body_unimplemented_clean_and_arity :: proc(t: ^testing.T) {
	none: check_case
	none_result, none_ok := check_source(t, &none, "package main\nmain :: proc() {\n\tunimplemented();\n}\n")
	if !none_ok {
		return
	}
	testing.expect_value(t, none_result.error, Check_Error.None)
	testing.expect_value(t, none_result.diagnostics, 0)
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\tunimplemented(message = \"a\");\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 0)
	many: check_case
	many_result, many_ok := check_source(t, &many, "package main\nmain :: proc() {\n\tunimplemented(\"a\", \"b\", \"c\");\n}\n")
	if !many_ok {
		return
	}
	testing.expect_value(t, many_result.error, Check_Error.None)
	testing.expect_value(t, many_result.diagnostics, 1)
	testing.expect_value(t, many.messages[0].code, "SEM015")
	testing.expect_value(t, many.messages[0].message, "Too many arguments for 'unimplemented', expected 0..=2 arguments, got 3")
	testing.expect_value(t, many.messages[0].primary.start, u64(31))
	testing.expect_value(t, many.messages[0].primary.end, u64(59))
	// A diverging call completes a valued procedure, so no
	// missing-return finding follows.
	completed: check_case
	completed_result, completed_ok := check_source(t, &completed, "package main\nfoo :: proc() -> int {\n\tunimplemented();\n}\nmain :: proc() {\n\t_ = foo();\n}\n")
	if !completed_ok {
		return
	}
	testing.expect_value(t, completed_result.error, Check_Error.None)
	testing.expect_value(t, completed_result.diagnostics, 0)
	valued: check_case
	valued_result, valued_ok := check_source(t, &valued, "package main\nmain :: proc() {\n\tx := unimplemented(\"a\");\n\t_ = x;\n}\n")
	if !valued_ok {
		return
	}
	testing.expect_value(t, valued_result.error, Check_Error.None)
	testing.expect_value(t, valued_result.diagnostics, 1)
	testing.expect_value(t, valued.messages[0].code, "SEM015")
	testing.expect_value(t, valued.messages[0].message, "'unimplemented(\"a\")' call does not return a value and cannot be used as a value")
	testing.expect_value(t, valued.messages[0].primary.start, u64(36))
	testing.expect_value(t, valued.messages[0].primary.end, u64(54))
}

@(test)
body_assertion_conversions :: proc(t: ^testing.T) {
	condition: check_case
	condition_result, condition_ok := check_source(t, &condition, "package main\nmain :: proc() {\n\tassert(1);\n}\n")
	if !condition_ok {
		return
	}
	testing.expect_value(t, condition_result.error, Check_Error.None)
	testing.expect_value(t, condition_result.diagnostics, 1)
	testing.expect_value(t, condition.messages[0].code, "SEM015")
	testing.expect_value(t, condition.messages[0].message, "Cannot convert '1' to 'bool' from 'untyped integer', got 1")
	testing.expect_value(t, condition.messages[0].primary.start, u64(38))
	testing.expect_value(t, condition.messages[0].primary.end, u64(39))
	message: check_case
	message_result, message_ok := check_source(t, &message, "package main\nmain :: proc() {\n\tassert(true, 42);\n}\n")
	if !message_ok {
		return
	}
	testing.expect_value(t, message_result.error, Check_Error.None)
	testing.expect_value(t, message_result.diagnostics, 1)
	testing.expect_value(t, message.messages[0].code, "SEM015")
	testing.expect_value(t, message.messages[0].message, "Cannot convert '42' to 'string' from 'untyped integer', got 42")
	testing.expect_value(t, message.messages[0].primary.start, u64(44))
	testing.expect_value(t, message.messages[0].primary.end, u64(46))
	panic_message: check_case
	panic_message_result, panic_message_ok := check_source(t, &panic_message, "package main\nmain :: proc() {\n\tpanic(42);\n}\n")
	if !panic_message_ok {
		return
	}
	testing.expect_value(t, panic_message_result.error, Check_Error.None)
	testing.expect_value(t, panic_message_result.diagnostics, 1)
	testing.expect_value(t, panic_message.messages[0].code, "SEM015")
	testing.expect_value(t, panic_message.messages[0].message, "Cannot convert '42' to 'string' from 'untyped integer', got 42")
	testing.expect_value(t, panic_message.messages[0].primary.start, u64(37))
	testing.expect_value(t, panic_message.messages[0].primary.end, u64(39))
	location: check_case
	location_result, location_ok := check_source(t, &location, "package main\nmain :: proc() {\n\tpanic(\"a\", \"b\");\n}\n")
	if !location_ok {
		return
	}
	testing.expect_value(t, location_result.error, Check_Error.None)
	testing.expect_value(t, location_result.diagnostics, 1)
	testing.expect_value(t, location.messages[0].code, "SEM015")
	testing.expect_value(t, location.messages[0].message, "Cannot convert untyped value '\"b\"' to 'Source_Code_Location' from 'untyped string'")
	testing.expect_value(t, location.messages[0].primary.start, u64(42))
	testing.expect_value(t, location.messages[0].primary.end, u64(45))
	typed: check_case
	typed_result, typed_ok := check_source(t, &typed, "package main\nmain :: proc() {\n\tx := 1;\n\tassert(x);\n}\n")
	if !typed_ok {
		return
	}
	testing.expect_value(t, typed_result.error, Check_Error.None)
	testing.expect_value(t, typed_result.diagnostics, 1)
	testing.expect_value(t, typed.messages[0].code, "SEM015")
	testing.expect_value(t, typed.messages[0].message, "Cannot assign value 'x' of type 'int' to 'bool' in a procedure argument")
	testing.expect_value(t, typed.messages[0].primary.start, u64(47))
	testing.expect_value(t, typed.messages[0].primary.end, u64(48))
}

@(test)
body_assertion_named :: proc(t: ^testing.T) {
	mixed: check_case
	mixed_result, mixed_ok := check_source(t, &mixed, "package main\nmain :: proc() {\n\tassert(condition = true, \"x\");\n}\n")
	if !mixed_ok {
		return
	}
	testing.expect_value(t, mixed_result.error, Check_Error.None)
	testing.expect_value(t, mixed_result.diagnostics, 1)
	testing.expect_value(t, mixed.messages[0].code, "SEM015")
	testing.expect_value(t, mixed.messages[0].message, "Non-named parameter is not allowed to follow named parameter i.e. 'field = value' in a procedure call")
	testing.expect_value(t, mixed.messages[0].primary.start, u64(56))
	testing.expect_value(t, mixed.messages[0].primary.end, u64(59))
	unknown: check_case
	unknown_result, unknown_ok := check_source(t, &unknown, "package main\nmain :: proc() {\n\tpanic(\"e\", foo = 1);\n}\n")
	if !unknown_ok {
		return
	}
	testing.expect_value(t, unknown_result.error, Check_Error.None)
	testing.expect_value(t, unknown_result.diagnostics, 1)
	testing.expect_value(t, unknown.messages[0].code, "SEM015")
	testing.expect_value(t, unknown.messages[0].message, "No parameter named 'foo' for this procedure type")
	testing.expect_value(t, unknown.messages[0].primary.start, u64(42))
	testing.expect_value(t, unknown.messages[0].primary.end, u64(49))
	duplicate: check_case
	duplicate_result, duplicate_ok := check_source(t, &duplicate, "package main\nmain :: proc() {\n\tassert(condition = true, condition = false);\n}\n")
	if !duplicate_ok {
		return
	}
	testing.expect_value(t, duplicate_result.error, Check_Error.None)
	testing.expect_value(t, duplicate_result.diagnostics, 1)
	testing.expect_value(t, duplicate.messages[0].code, "SEM015")
	testing.expect_value(t, duplicate.messages[0].message, "Duplicate parameter 'condition' in procedure call")
	testing.expect_value(t, duplicate.messages[0].primary.start, u64(56))
	testing.expect_value(t, duplicate.messages[0].primary.end, u64(73))
}

@(test)
body_assertion_diverges :: proc(t: ^testing.T) {
	after_panic: check_case
	after_panic_result, after_panic_ok := check_source(t, &after_panic, "package main\nmain :: proc() {\n\tpanic(\"e\");\n\t_ = 1;\n}\n")
	if !after_panic_ok {
		return
	}
	testing.expect_value(t, after_panic_result.error, Check_Error.None)
	testing.expect_value(t, after_panic_result.diagnostics, 1)
	testing.expect_value(t, after_panic.messages[0].code, "SEM026")
	testing.expect_value(t, after_panic.messages[0].message, "Statements after a diverging procedure call are never executed")
	testing.expect_value(t, after_panic.messages[0].primary.start, u64(31))
	testing.expect_value(t, after_panic.messages[0].primary.end, u64(41))
	// A diverging call completes a valued procedure, so no
	// missing-return finding follows.
	completed: check_case
	completed_result, completed_ok := check_source(t, &completed, "package main\nfoo :: proc() -> int {\n\tunreachable();\n}\nmain :: proc() {\n\t_ = foo();\n}\n")
	if !completed_ok {
		return
	}
	testing.expect_value(t, completed_result.error, Check_Error.None)
	testing.expect_value(t, completed_result.diagnostics, 0)
	// `assert` never diverges: following statements stay clean.
	soft: check_case
	soft_result, soft_ok := check_source(t, &soft, "package main\nmain :: proc() {\n\tassert(false);\n\t_ = 1;\n}\n")
	if !soft_ok {
		return
	}
	testing.expect_value(t, soft_result.error, Check_Error.None)
	testing.expect_value(t, soft_result.diagnostics, 0)
	// Value positions take the no-value shape with the full call
	// spelling instead of diverging.
	valued: check_case
	valued_result, valued_ok := check_source(t, &valued, "package main\nmain :: proc() {\n\tx := panic(\"e\");\n\t_ = x;\n}\n")
	if !valued_ok {
		return
	}
	testing.expect_value(t, valued_result.error, Check_Error.None)
	testing.expect_value(t, valued_result.diagnostics, 1)
	testing.expect_value(t, valued.messages[0].code, "SEM015")
	testing.expect_value(t, valued.messages[0].message, "'panic(\"e\")' call does not return a value and cannot be used as a value")
	testing.expect_value(t, valued.messages[0].primary.start, u64(36))
	testing.expect_value(t, valued.messages[0].primary.end, u64(46))
}

@(test)
body_assertion_or_else :: proc(t: ^testing.T) {
	// `or_else` fallbacks check through the assertion builtins:
	// an erroneous `panic()` poisons like any other fallback.
	missing: check_case
	missing_result, missing_ok := check_source(t, &missing, "package main\nf :: proc() -> (int, bool) {\n\treturn 1, false;\n}\nmain :: proc() {\n\tx := f() or_else panic();\n\t_ = x;\n}\n")
	if !missing_ok {
		return
	}
	testing.expect_value(t, missing_result.error, Check_Error.None)
	testing.expect_value(t, missing_result.diagnostics, 1)
	testing.expect_value(t, missing.messages[0].message, "Parameter 'message' of type 'string' is missing in procedure call")
	testing.expect_value(t, missing.messages[0].primary.start, u64(97))
	testing.expect_value(t, missing.messages[0].primary.end, u64(104))
	// A clean diverging fallback answers the first result type
	// in value position.
	clean: check_case
	clean_result, clean_ok := check_source(t, &clean, "package main\nf :: proc() -> (int, bool) {\n\treturn 1, false;\n}\nmain :: proc() {\n\tx := f() or_else panic(\"e\");\n\t_ = x;\n}\n")
	if !clean_ok {
		return
	}
	testing.expect_value(t, clean_result.error, Check_Error.None)
	testing.expect_value(t, clean_result.diagnostics, 0)
	// Pair-operand forms still report unused in statement
	// position, even when the fallback diverges.
	unused: check_case
	unused_result, unused_ok := check_source(t, &unused, "package main\nf :: proc() -> (int, bool) {\n\treturn 1, false;\n}\nmain :: proc() {\n\tf() or_else panic(\"e\");\n}\n")
	if !unused_ok {
		return
	}
	testing.expect_value(t, unused_result.error, Check_Error.None)
	testing.expect_value(t, unused_result.diagnostics, 1)
	testing.expect_value(t, unused.messages[0].message, "Expression is not used: 'f() or_else panic(\"e\")'")
	testing.expect_value(t, unused.messages[0].primary.start, u64(80))
	testing.expect_value(t, unused.messages[0].primary.end, u64(102))
	// Deferred pair forms report unused the same way, while
	// lone boolean operands conclude quietly.
	deferred: check_case
	deferred_result, deferred_ok := check_source(t, &deferred, "package main\nf :: proc() -> (int, bool) {\n\treturn 1, false;\n}\nmain :: proc() {\n\tdefer f() or_else unreachable();\n}\n")
	if !deferred_ok {
		return
	}
	testing.expect_value(t, deferred_result.error, Check_Error.None)
	testing.expect_value(t, deferred_result.diagnostics, 1)
	testing.expect_value(t, deferred.messages[0].message, "Expression is not used: 'f() or_else unreachable()'")
	bool_quiet: check_case
	bool_quiet_result, bool_quiet_ok := check_source(t, &bool_quiet, "package main\nmain :: proc() {\n\tok := false;\n\t_ = ok;\n\tdefer ok or_else panic(\"e\");\n}\n")
	if !bool_quiet_ok {
		return
	}
	testing.expect_value(t, bool_quiet_result.error, Check_Error.None)
	testing.expect_value(t, bool_quiet_result.diagnostics, 0)
}

@(test)
body_size_of_clean :: proc(t: ^testing.T) {
	// Types, typed values, and untyped constants all answer
	// untyped integer extents.
	one: check_case
	one_result, one_ok := check_source(t, &one, "package main\nmain :: proc() {\n\tx := size_of(int);\n\t_ = x;\n}\n")
	if !one_ok {
		return
	}
	testing.expect_value(t, one_result.error, Check_Error.None)
	testing.expect_value(t, one_result.diagnostics, 0)
	valued: check_case
	valued_result, valued_ok := check_source(t, &valued, "package main\nmain :: proc() {\n\ts := \"hi\";\n\tn := size_of(s);\n\t_ = n;\n\t_ = s;\n}\n")
	if !valued_ok {
		return
	}
	testing.expect_value(t, valued_result.error, Check_Error.None)
	testing.expect_value(t, valued_result.diagnostics, 0)
	aligned: check_case
	aligned_result, aligned_ok := check_source(t, &aligned, "package main\nS :: struct { a: u8, b: int }\nmain :: proc() {\n\ty := align_of(S);\n\t_ = y;\n}\n")
	if !aligned_ok {
		return
	}
	testing.expect_value(t, aligned_result.error, Check_Error.None)
	testing.expect_value(t, aligned_result.diagnostics, 0)
	// Extents answer constants usable in constant contexts.
	constant: check_case
	constant_result, constant_ok := check_source(t, &constant, "package main\nA :: size_of(u8)\nmain :: proc() {\n\ta: [A]int\n\t_ = a\n}\n")
	if !constant_ok {
		return
	}
	testing.expect_value(t, constant_result.error, Check_Error.None)
	testing.expect_value(t, constant_result.diagnostics, 0)
	// A shadowing file-level declaration wins over the builtin:
	// the call checks as an ordinary procedure call.
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\nsize_of :: proc(x: int) -> int {\n\treturn x\n}\nmain :: proc() {\n\tx := size_of(1)\n\t_ = x\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
}

@(test)
body_size_of_rejects :: proc(t: ^testing.T) {
	few: check_case
	few_result, few_ok := check_source(t, &few, "package main\nmain :: proc() {\n\tx := size_of();\n\t_ = x;\n}\n")
	if !few_ok {
		return
	}
	testing.expect_value(t, few_result.error, Check_Error.None)
	testing.expect_value(t, few_result.diagnostics, 1)
	testing.expect_value(t, few.messages[0].code, "SEM013")
	testing.expect_value(t, few.messages[0].message, "Too few arguments for 'size_of', expected 1, got 0")
	testing.expect_value(t, few.messages[0].primary.start, u64(44))
	testing.expect_value(t, few.messages[0].primary.end, u64(44))
	many: check_case
	many_result, many_ok := check_source(t, &many, "package main\nmain :: proc() {\n\tx := size_of(int, int);\n\t_ = x;\n}\n")
	if !many_ok {
		return
	}
	testing.expect_value(t, many_result.error, Check_Error.None)
	testing.expect_value(t, many_result.diagnostics, 1)
	testing.expect_value(t, many.messages[0].code, "SEM013")
	testing.expect_value(t, many.messages[0].message, "Too many arguments for 'size_of', expected 1, got 2")
	testing.expect_value(t, many.messages[0].primary.start, u64(52))
	testing.expect_value(t, many.messages[0].primary.end, u64(52))
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\tx := size_of(T = int);\n\t_ = x;\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 1)
	testing.expect_value(t, named.messages[0].code, "SEM013")
	testing.expect_value(t, named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, named.messages[0].primary.start, u64(36))
	testing.expect_value(t, named.messages[0].primary.end, u64(52))
	mixed: check_case
	mixed_result, mixed_ok := check_source(t, &mixed, "package main\nmain :: proc() {\n\tx := size_of(1, T = int);\n\t_ = x;\n}\n")
	if !mixed_ok {
		return
	}
	testing.expect_value(t, mixed_result.error, Check_Error.None)
	testing.expect_value(t, mixed_result.diagnostics, 1)
	testing.expect_value(t, mixed.messages[0].code, "SEM013")
	testing.expect_value(t, mixed.messages[0].message, "Mixture of 'field = value' and value elements in a builtin call is not allowed")
	testing.expect_value(t, mixed.messages[0].primary.start, u64(47))
	testing.expect_value(t, mixed.messages[0].primary.end, u64(54))
}

@(test)
body_size_of_conversions :: proc(t: ^testing.T) {
	goal: check_case
	goal_result, goal_ok := check_source(t, &goal, "package main\nmain :: proc() {\n\tx: string = size_of(int);\n\t_ = x;\n}\n")
	if !goal_ok {
		return
	}
	testing.expect_value(t, goal_result.error, Check_Error.None)
	testing.expect_value(t, goal_result.diagnostics, 1)
	testing.expect_value(t, goal.messages[0].message, "Cannot convert 'size_of(int)' to 'string' from 'untyped integer', got 8")
	testing.expect_value(t, goal.messages[0].primary.start, u64(43))
	testing.expect_value(t, goal.messages[0].primary.end, u64(55))
	rune_goal: check_case
	rune_goal_result, rune_goal_ok := check_source(t, &rune_goal, "package main\nmain :: proc() {\n\tx: string = size_of('a');\n\t_ = x;\n}\n")
	if !rune_goal_ok {
		return
	}
	testing.expect_value(t, rune_goal_result.error, Check_Error.None)
	testing.expect_value(t, rune_goal_result.diagnostics, 1)
	testing.expect_value(t, rune_goal.messages[0].message, "Cannot convert 'size_of('a')' to 'string' from 'untyped integer', got 4")
	nothing: check_case
	nothing_result, nothing_ok := check_source(t, &nothing, "package main\nmain :: proc() {\n\tx := size_of(nil);\n\t_ = x;\n}\n")
	if !nothing_ok {
		return
	}
	testing.expect_value(t, nothing_result.error, Check_Error.None)
	testing.expect_value(t, nothing_result.diagnostics, 1)
	testing.expect_value(t, nothing.messages[0].code, "SEM013")
	testing.expect_value(t, nothing.messages[0].message, "Expected a type or value for 'size_of'")
	testing.expect_value(t, nothing.messages[0].primary.start, u64(44))
	testing.expect_value(t, nothing.messages[0].primary.end, u64(47))
}

@(test)
body_size_of_require :: proc(t: ^testing.T) {
	// Bare queries report result-use at the call span.
	bare: check_case
	bare_result, bare_ok := check_source(t, &bare, "package main\nmain :: proc() {\n\tsize_of(int);\n}\n")
	if !bare_ok {
		return
	}
	testing.expect_value(t, bare_result.error, Check_Error.None)
	testing.expect_value(t, bare_result.diagnostics, 1)
	testing.expect_value(t, bare.messages[0].code, "SEM032")
	testing.expect_value(t, bare.messages[0].message, "'size_of' requires that its results must be handled")
	testing.expect_value(t, bare.messages[0].primary.start, u64(31))
	testing.expect_value(t, bare.messages[0].primary.end, u64(43))
	// Parenthesized queries report at the parenthesis span.
	paren: check_case
	paren_result, paren_ok := check_source(t, &paren, "package main\nmain :: proc() {\n\t(size_of(int));\n}\n")
	if !paren_ok {
		return
	}
	testing.expect_value(t, paren_result.error, Check_Error.None)
	testing.expect_value(t, paren_result.diagnostics, 1)
	testing.expect_value(t, paren.messages[0].code, "SEM032")
	testing.expect_value(t, paren.messages[0].message, "'size_of' requires that its results must be handled")
	testing.expect_value(t, paren.messages[0].primary.start, u64(31))
	testing.expect_value(t, paren.messages[0].primary.end, u64(45))
	// Deferred queries report the same way.
	deferred: check_case
	deferred_result, deferred_ok := check_source(t, &deferred, "package main\nmain :: proc() {\n\tdefer size_of(int);\n}\n")
	if !deferred_ok {
		return
	}
	testing.expect_value(t, deferred_result.error, Check_Error.None)
	testing.expect_value(t, deferred_result.diagnostics, 1)
	testing.expect_value(t, deferred.messages[0].code, "SEM032")
	testing.expect_value(t, deferred.messages[0].message, "'size_of' requires that its results must be handled")
	testing.expect_value(t, deferred.messages[0].primary.start, u64(37))
	testing.expect_value(t, deferred.messages[0].primary.end, u64(49))
	// Assigned results never report.
	used: check_case
	used_result, used_ok := check_source(t, &used, "package main\nmain :: proc() {\n\tx := align_of(int);\n\t_ = x;\n}\n")
	if !used_ok {
		return
	}
	testing.expect_value(t, used_result.error, Check_Error.None)
	testing.expect_value(t, used_result.diagnostics, 0)
}

@(test)
body_len_clean :: proc(t: ^testing.T) {
	// Strings, slices, arrays, dynamic arrays, and maps answer;
	// fixed arrays and constant strings answer untyped.
	str: check_case
	str_result, str_ok := check_source(t, &str, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tn := len(s)\n\t_ = n\n\t_ = s\n}\n")
	if !str_ok {
		return
	}
	testing.expect_value(t, str_result.error, Check_Error.None)
	testing.expect_value(t, str_result.diagnostics, 0)
	array: check_case
	array_result, array_ok := check_source(t, &array, "package main\nmain :: proc() {\n\ta: [4]int\n\tn := len(a)\n\t_ = n\n\t_ = a\n}\n")
	if !array_ok {
		return
	}
	testing.expect_value(t, array_result.error, Check_Error.None)
	testing.expect_value(t, array_result.diagnostics, 0)
	fixed: check_case
	fixed_result, fixed_ok := check_source(t, &fixed, "package main\nN :: len([4]int{1, 2, 3, 4})\nmain :: proc() {\n\ta: [N]int\n\t_ = a\n}\n")
	if !fixed_ok {
		return
	}
	testing.expect_value(t, fixed_result.error, Check_Error.None)
	testing.expect_value(t, fixed_result.diagnostics, 0)
	capped: check_case
	capped_result, capped_ok := check_source(t, &capped, "package main\nmain :: proc() {\n\ta: [4]int\n\tn := cap(a)\n\t_ = n\n\t_ = a\n}\n")
	if !capped_ok {
		return
	}
	testing.expect_value(t, capped_result.error, Check_Error.None)
	testing.expect_value(t, capped_result.diagnostics, 0)
	mapped: check_case
	mapped_result, mapped_ok := check_source(t, &mapped, "package main\nmain :: proc() {\n\tm := map[string]int{}\n\tn := len(m)\n\t_ = n\n\t_ = m\n}\n")
	if !mapped_ok {
		return
	}
	testing.expect_value(t, mapped_result.error, Check_Error.None)
	testing.expect_value(t, mapped_result.diagnostics, 0)
	// A shadowing file-level declaration wins over the builtin:
	// the call checks as an ordinary procedure call.
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\nlen :: proc(x: int) -> int {\n\treturn x\n}\nmain :: proc() {\n\tn := len(1)\n\t_ = n\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
}

@(test)
body_len_rejects :: proc(t: ^testing.T) {
	arity: check_case
	arity_result, arity_ok := check_source(t, &arity, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tn := len(s, s)\n\t_ = n\n\t_ = s\n}\n")
	if !arity_ok {
		return
	}
	testing.expect_value(t, arity_result.error, Check_Error.None)
	testing.expect_value(t, arity_result.diagnostics, 1)
	testing.expect_value(t, arity.messages[0].code, "SEM013")
	testing.expect_value(t, arity.messages[0].message, "Too many arguments for 'len', expected 1, got 2")
	testing.expect_value(t, arity.messages[0].primary.start, u64(55))
	testing.expect_value(t, arity.messages[0].primary.end, u64(55))
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tn := len(x = s)\n\t_ = n\n\t_ = s\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 1)
	testing.expect_value(t, named.messages[0].code, "SEM013")
	testing.expect_value(t, named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, named.messages[0].primary.start, u64(47))
	testing.expect_value(t, named.messages[0].primary.end, u64(57))
	mixed: check_case
	mixed_result, mixed_ok := check_source(t, &mixed, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tn := len(s, x = s)\n\t_ = n\n\t_ = s\n}\n")
	if !mixed_ok {
		return
	}
	testing.expect_value(t, mixed_result.error, Check_Error.None)
	testing.expect_value(t, mixed_result.diagnostics, 1)
	testing.expect_value(t, mixed.messages[0].code, "SEM013")
	testing.expect_value(t, mixed.messages[0].message, "Mixture of 'field = value' and value elements in a builtin call is not allowed")
	testing.expect_value(t, mixed.messages[0].primary.start, u64(54))
	testing.expect_value(t, mixed.messages[0].primary.end, u64(59))
	domain: check_case
	domain_result, domain_ok := check_source(t, &domain, "package main\nmain :: proc() {\n\tx := len(1)\n\t_ = x\n}\n")
	if !domain_ok {
		return
	}
	testing.expect_value(t, domain_result.error, Check_Error.None)
	testing.expect_value(t, domain_result.diagnostics, 1)
	testing.expect_value(t, domain.messages[0].code, "SEM013")
	testing.expect_value(t, domain.messages[0].message, "'len' is not supported for 'untyped integer'")
	testing.expect_value(t, domain.messages[0].primary.start, u64(36))
	testing.expect_value(t, domain.messages[0].primary.end, u64(42))
	voided: check_case
	voided_result, voided_ok := check_source(t, &voided, "package main\nfoo :: proc() {}\nmain :: proc() {\n\tx := len(foo())\n\t_ = x\n}\n")
	if !voided_ok {
		return
	}
	testing.expect_value(t, voided_result.error, Check_Error.None)
	testing.expect_value(t, voided_result.diagnostics, 1)
	testing.expect_value(t, voided.messages[0].code, "SEM015")
	testing.expect_value(t, voided.messages[0].message, "'foo()' call does not return a value and cannot be used as a value")
	testing.expect_value(t, voided.messages[0].primary.start, u64(57))
	testing.expect_value(t, voided.messages[0].primary.end, u64(62))
}

@(test)
body_len_gates :: proc(t: ^testing.T) {
	// Multi-result arguments report where a single value is
	// required.
	multi: check_case
	multi_result, multi_ok := check_source(t, &multi, "package main\npair :: proc() -> (int, int) {\n\treturn 1, 2\n}\nmain :: proc() {\n\tx := len(pair())\n\t_ = x\n}\n")
	if !multi_ok {
		return
	}
	testing.expect_value(t, multi_result.error, Check_Error.None)
	testing.expect_value(t, multi_result.diagnostics, 1)
	testing.expect_value(t, multi.messages[0].code, "SEM015")
	testing.expect_value(t, multi.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, multi.messages[0].primary.start, u64(86))
	testing.expect_value(t, multi.messages[0].primary.end, u64(92))
	// A `cap` of a string is outside the domain.
	capped: check_case
	capped_result, capped_ok := check_source(t, &capped, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tx := cap(s)\n\t_ = x\n\t_ = s\n}\n")
	if !capped_ok {
		return
	}
	testing.expect_value(t, capped_result.error, Check_Error.None)
	testing.expect_value(t, capped_result.diagnostics, 1)
	testing.expect_value(t, capped.messages[0].code, "SEM013")
	testing.expect_value(t, capped.messages[0].message, "'cap' is not supported for 'string'")
	testing.expect_value(t, capped.messages[0].primary.start, u64(47))
	testing.expect_value(t, capped.messages[0].primary.end, u64(53))
}

@(test)
body_len_require :: proc(t: ^testing.T) {
	// Bare queries report result-use at the call span.
	bare: check_case
	bare_result, bare_ok := check_source(t, &bare, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tlen(s)\n\t_ = s\n}\n")
	if !bare_ok {
		return
	}
	testing.expect_value(t, bare_result.error, Check_Error.None)
	testing.expect_value(t, bare_result.diagnostics, 1)
	testing.expect_value(t, bare.messages[0].code, "SEM032")
	testing.expect_value(t, bare.messages[0].message, "'len' requires that its results must be handled")
	testing.expect_value(t, bare.messages[0].primary.start, u64(42))
	testing.expect_value(t, bare.messages[0].primary.end, u64(48))
	// Parenthesized queries report at the parenthesis span.
	paren: check_case
	paren_result, paren_ok := check_source(t, &paren, "package main\nmain :: proc() {\n\ts := \"hi\"\n\t(len(s))\n\t_ = s\n}\n")
	if !paren_ok {
		return
	}
	testing.expect_value(t, paren_result.error, Check_Error.None)
	testing.expect_value(t, paren_result.diagnostics, 1)
	testing.expect_value(t, paren.messages[0].code, "SEM032")
	testing.expect_value(t, paren.messages[0].message, "'len' requires that its results must be handled")
	testing.expect_value(t, paren.messages[0].primary.start, u64(42))
	testing.expect_value(t, paren.messages[0].primary.end, u64(50))
	// Deferred queries report the same way.
	deferred: check_case
	deferred_result, deferred_ok := check_source(t, &deferred, "package main\nmain :: proc() {\n\ts := \"hi\"\n\tdefer len(s)\n\t_ = s\n}\n")
	if !deferred_ok {
		return
	}
	testing.expect_value(t, deferred_result.error, Check_Error.None)
	testing.expect_value(t, deferred_result.diagnostics, 1)
	testing.expect_value(t, deferred.messages[0].code, "SEM032")
	testing.expect_value(t, deferred.messages[0].message, "'len' requires that its results must be handled")
	testing.expect_value(t, deferred.messages[0].primary.start, u64(48))
	testing.expect_value(t, deferred.messages[0].primary.end, u64(54))
	// Assigned results never report.
	used: check_case
	used_result, used_ok := check_source(t, &used, "package main\nmain :: proc() {\n\ta: [4]int\n\tn := cap(a)\n\t_ = n\n\t_ = a\n}\n")
	if !used_ok {
		return
	}
	testing.expect_value(t, used_result.error, Check_Error.None)
	testing.expect_value(t, used_result.diagnostics, 0)
}

@(test)
body_offset_clean :: proc(t: ^testing.T) {
	// Struct types, selectors, constant strings, distinct
	// bindings, and shadowed builtins all answer.
	basic: check_case
	basic_result, basic_ok := check_source(t, &basic, "package main\nS :: struct { x: int, y: int }\nmain :: proc() {\n\tn: uintptr = offset_of(S, y)\n\t_ = n\n}\n")
	if !basic_ok {
		return
	}
	testing.expect_value(t, basic_result.error, Check_Error.None)
	testing.expect_value(t, basic_result.diagnostics, 0)
	sel: check_case
	sel_result, sel_ok := check_source(t, &sel, "package main\nS :: struct { x: int, y: int }\nmain :: proc() {\n\ts: S\n\tn: uintptr = offset_of(s.y)\n\t_ = n\n\t_ = s\n}\n")
	if !sel_ok {
		return
	}
	testing.expect_value(t, sel_result.error, Check_Error.None)
	testing.expect_value(t, sel_result.diagnostics, 0)
	folded: check_case
	folded_result, folded_ok := check_source(t, &folded, "package main\nS :: struct { a: u8, b: int }\nN :: offset_of(S, b)\nmain :: proc() {\n\ta: [N]int\n\tb: [8]int\n\ta = b\n}\n")
	if !folded_ok {
		return
	}
	testing.expect_value(t, folded_result.error, Check_Error.None)
	testing.expect_value(t, folded_result.diagnostics, 0)
	bystring: check_case
	bystring_result, bystring_ok := check_source(t, &bystring, "package main\nS :: struct { x: int, y: int }\nF :: \"y\"\nN :: offset_of_by_string(S, F)\nmain :: proc() {\n\ta: [N]int\n\tb: [8]int\n\ta = b\n}\n")
	if !bystring_ok {
		return
	}
	testing.expect_value(t, bystring_result.error, Check_Error.None)
	testing.expect_value(t, bystring_result.diagnostics, 0)
	// A shadowing file-level declaration wins over the builtin:
	// the call checks as an ordinary procedure call.
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\noffset_of :: proc(x: int) -> int {\n\treturn x\n}\nmain :: proc() {\n\tn := offset_of(1)\n\t_ = n\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
}

@(test)
body_offset_rejects :: proc(t: ^testing.T) {
	arity: check_case
	arity_result, arity_ok := check_source(t, &arity, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of(S, x, y)\n\t_ = n\n}\n")
	if !arity_ok {
		return
	}
	testing.expect_value(t, arity_result.error, Check_Error.None)
	testing.expect_value(t, arity_result.diagnostics, 1)
	testing.expect_value(t, arity.messages[0].code, "SEM013")
	testing.expect_value(t, arity.messages[0].message, "Expected either 1 or 2 arguments to 'offset_of', in the format of 'offset_of(Type, field)', 'offset_of(value.field)'")
	testing.expect_value(t, arity.messages[0].primary.start, u64(69))
	testing.expect_value(t, arity.messages[0].primary.end, u64(70))
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of(T = S)\n\t_ = n\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 1)
	testing.expect_value(t, named.messages[0].code, "SEM013")
	testing.expect_value(t, named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, named.messages[0].primary.start, u64(59))
	testing.expect_value(t, named.messages[0].primary.end, u64(75))
	mixed: check_case
	mixed_result, mixed_ok := check_source(t, &mixed, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of(S, F = x)\n\t_ = n\n}\n")
	if !mixed_ok {
		return
	}
	testing.expect_value(t, mixed_result.error, Check_Error.None)
	testing.expect_value(t, mixed_result.diagnostics, 1)
	testing.expect_value(t, mixed.messages[0].code, "SEM013")
	testing.expect_value(t, mixed.messages[0].message, "Mixture of 'field = value' and value elements in a builtin call is not allowed")
	testing.expect_value(t, mixed.messages[0].primary.start, u64(72))
	testing.expect_value(t, mixed.messages[0].primary.end, u64(77))
	domain: check_case
	domain_result, domain_ok := check_source(t, &domain, "package main\nS :: struct { x: int, y: int }\nmain :: proc() {\n\tn := offset_of(S, zzz)\n\t_ = n\n}\n")
	if !domain_ok {
		return
	}
	testing.expect_value(t, domain_result.error, Check_Error.None)
	testing.expect_value(t, domain_result.diagnostics, 1)
	testing.expect_value(t, domain.messages[0].code, "SEM013")
	testing.expect_value(t, domain.messages[0].message, "'S' has no field named 'zzz'")
	voided: check_case
	voided_result, voided_ok := check_source(t, &voided, "package main\nfoo :: proc() {}\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of(foo(), x)\n\t_ = n\n}\n")
	if !voided_ok {
		return
	}
	testing.expect_value(t, voided_result.error, Check_Error.None)
	testing.expect_value(t, voided_result.diagnostics, 1)
	testing.expect_value(t, voided.messages[0].code, "SEM015")
	testing.expect_value(t, voided.messages[0].message, "'foo()' call does not return a value and cannot be used as a value")
	testing.expect_value(t, voided.messages[0].primary.start, u64(86))
	testing.expect_value(t, voided.messages[0].primary.end, u64(91))
}

@(test)
body_offset_gates :: proc(t: ^testing.T) {
	// Multi-result arguments report where a single value is
	// required.
	multi: check_case
	multi_result, multi_ok := check_source(t, &multi, "package main\npair :: proc() -> (int, int) {\nreturn 1, 2\n}\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of(pair(), x)\n\t_ = n\n}\n")
	if !multi_ok {
		return
	}
	testing.expect_value(t, multi_result.error, Check_Error.None)
	testing.expect_value(t, multi_result.diagnostics, 1)
	testing.expect_value(t, multi.messages[0].code, "SEM015")
	testing.expect_value(t, multi.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, multi.messages[0].primary.start, u64(114))
	testing.expect_value(t, multi.messages[0].primary.end, u64(120))
	// Pointer crossings report embedded at the type argument.
	embedded: check_case
	embedded_result, embedded_ok := check_source(t, &embedded, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of(^S, x)\n\t_ = n\n}\n")
	if !embedded_ok {
		return
	}
	testing.expect_value(t, embedded_result.error, Check_Error.None)
	testing.expect_value(t, embedded_result.diagnostics, 1)
	testing.expect_value(t, embedded.messages[0].code, "SEM013")
	testing.expect_value(t, embedded.messages[0].message, "Field 'x' is embedded via a pointer in '^S'")
	testing.expect_value(t, embedded.messages[0].primary.start, u64(69))
	testing.expect_value(t, embedded.messages[0].primary.end, u64(71))
	// Parenthesized non-types report the expected shape before
	// the value rule runs at the inner span.
	paren: check_case
	paren_result, paren_ok := check_source(t, &paren, "package main\nfoo :: proc() {}\nS :: struct { x: int }\nmain :: proc() {\n\tn := offset_of((foo()), x)\n\t_ = n\n}\n")
	if !paren_ok {
		return
	}
	testing.expect_value(t, paren_result.error, Check_Error.None)
	testing.expect_value(t, paren_result.diagnostics, 2)
	testing.expect_value(t, paren.messages[0].code, "SEM013")
	testing.expect_value(t, paren.messages[0].message, "Expected a type for 'offset_of'")
	testing.expect_value(t, paren.messages[0].primary.start, u64(86))
	testing.expect_value(t, paren.messages[0].primary.end, u64(93))
	testing.expect_value(t, paren.messages[1].code, "SEM015")
	testing.expect_value(t, paren.messages[1].primary.start, u64(87))
	testing.expect_value(t, paren.messages[1].primary.end, u64(92))
	// Answers carry the typed `uintptr` goal.
	goal: check_case
	goal_result, goal_ok := check_source(t, &goal, "package main\nS :: struct { x: int, y: int }\nmain :: proc() {\n\tx: string = offset_of(S, y)\n\t_ = x\n}\n")
	if !goal_ok {
		return
	}
	testing.expect_value(t, goal_result.error, Check_Error.None)
	testing.expect_value(t, goal_result.diagnostics, 1)
	testing.expect_value(t, goal.messages[0].code, "SEM016")
}

@(test)
body_offset_require :: proc(t: ^testing.T) {
	// Bare queries report result-use at the call span.
	bare: check_case
	bare_result, bare_ok := check_source(t, &bare, "package main\nS :: struct { x: int }\nmain :: proc() {\n\toffset_of(S, x)\n}\n")
	if !bare_ok {
		return
	}
	testing.expect_value(t, bare_result.error, Check_Error.None)
	testing.expect_value(t, bare_result.diagnostics, 1)
	testing.expect_value(t, bare.messages[0].code, "SEM032")
	testing.expect_value(t, bare.messages[0].message, "'offset_of' requires that its results must be handled")
	testing.expect_value(t, bare.messages[0].primary.start, u64(54))
	testing.expect_value(t, bare.messages[0].primary.end, u64(69))
	// Parenthesized queries report at the parenthesis span.
	wrapped: check_case
	wrapped_result, wrapped_ok := check_source(t, &wrapped, "package main\nS :: struct { x: int }\nmain :: proc() {\n\t(offset_of(S, x))\n}\n")
	if !wrapped_ok {
		return
	}
	testing.expect_value(t, wrapped_result.error, Check_Error.None)
	testing.expect_value(t, wrapped_result.diagnostics, 1)
	testing.expect_value(t, wrapped.messages[0].code, "SEM032")
	testing.expect_value(t, wrapped.messages[0].message, "'offset_of' requires that its results must be handled")
	testing.expect_value(t, wrapped.messages[0].primary.start, u64(54))
	testing.expect_value(t, wrapped.messages[0].primary.end, u64(71))
	// Deferred queries report the same way.
	deferred: check_case
	deferred_result, deferred_ok := check_source(t, &deferred, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tdefer offset_of(S, x)\n}\n")
	if !deferred_ok {
		return
	}
	testing.expect_value(t, deferred_result.error, Check_Error.None)
	testing.expect_value(t, deferred_result.diagnostics, 1)
	testing.expect_value(t, deferred.messages[0].code, "SEM032")
	testing.expect_value(t, deferred.messages[0].message, "'offset_of' requires that its results must be handled")
	testing.expect_value(t, deferred.messages[0].primary.start, u64(60))
	testing.expect_value(t, deferred.messages[0].primary.end, u64(75))
	// Assigned results never report.
	used: check_case
	used_result, used_ok := check_source(t, &used, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tn: uintptr = offset_of_by_string(S, \"x\")\n\t_ = n\n}\n")
	if !used_ok {
		return
	}
	testing.expect_value(t, used_result.error, Check_Error.None)
	testing.expect_value(t, used_result.diagnostics, 0)
}

@(test)
body_type_info_clean :: proc(t: ^testing.T) {
	// Types, typeid values, and shadowed builtins all answer.
	basic: check_case
	basic_result, basic_ok := check_source(t, &basic, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tt := type_info_of(S)\n\t_ = t\n}\n")
	if !basic_ok {
		return
	}
	testing.expect_value(t, basic_result.error, Check_Error.None)
	testing.expect_value(t, basic_result.diagnostics, 0)
	stored: check_case
	stored_result, stored_ok := check_source(t, &stored, "package main\nmain :: proc() {\n\tid := typeid_of(int)\n\tt := type_info_of(id)\n\t_ = t\n\t_ = id\n}\n")
	if !stored_ok {
		return
	}
	testing.expect_value(t, stored_result.error, Check_Error.None)
	testing.expect_value(t, stored_result.diagnostics, 0)
	called: check_case
	called_result, called_ok := check_source(t, &called, "package main\nmain :: proc() {\n\tt := type_info_of(typeid_of(int))\n\t_ = t\n}\n")
	if !called_ok {
		return
	}
	testing.expect_value(t, called_result.error, Check_Error.None)
	testing.expect_value(t, called_result.diagnostics, 0)
	// A shadowing file-level declaration wins over the builtin:
	// the call checks as an ordinary procedure call.
	shadow: check_case
	shadow_result, shadow_ok := check_source(t, &shadow, "package main\ntype_info_of :: proc(x: int) -> int {\n\treturn x\n}\nmain :: proc() {\n\tn := type_info_of(1)\n\t_ = n\n}\n")
	if !shadow_ok {
		return
	}
	testing.expect_value(t, shadow_result.error, Check_Error.None)
	testing.expect_value(t, shadow_result.diagnostics, 0)
}

@(test)
body_type_info_rejects :: proc(t: ^testing.T) {
	arity_few: check_case
	arity_few_result, arity_few_ok := check_source(t, &arity_few, "package main\nmain :: proc() {\n\tt := type_info_of()\n\t_ = t\n}\n")
	if !arity_few_ok {
		return
	}
	testing.expect_value(t, arity_few_result.error, Check_Error.None)
	testing.expect_value(t, arity_few_result.diagnostics, 1)
	testing.expect_value(t, arity_few.messages[0].code, "SEM013")
	testing.expect_value(t, arity_few.messages[0].message, "Too few arguments for 'type_info_of', expected 1, got 0")
	testing.expect_value(t, arity_few.messages[0].primary.start, u64(49))
	testing.expect_value(t, arity_few.messages[0].primary.end, u64(49))
	arity_many: check_case
	arity_many_result, arity_many_ok := check_source(t, &arity_many, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tt := type_info_of(S, S)\n\t_ = t\n}\n")
	if !arity_many_ok {
		return
	}
	testing.expect_value(t, arity_many_result.error, Check_Error.None)
	testing.expect_value(t, arity_many_result.diagnostics, 1)
	testing.expect_value(t, arity_many.messages[0].code, "SEM013")
	testing.expect_value(t, arity_many.messages[0].message, "Too many arguments for 'type_info_of', expected 1, got 2")
	testing.expect_value(t, arity_many.messages[0].primary.start, u64(76))
	testing.expect_value(t, arity_many.messages[0].primary.end, u64(76))
	named: check_case
	named_result, named_ok := check_source(t, &named, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tt := type_info_of(T = S)\n\t_ = t\n}\n")
	if !named_ok {
		return
	}
	testing.expect_value(t, named_result.error, Check_Error.None)
	testing.expect_value(t, named_result.diagnostics, 1)
	testing.expect_value(t, named.messages[0].code, "SEM013")
	testing.expect_value(t, named.messages[0].message, "'field = value' calling is not allowed on built-in procedures")
	testing.expect_value(t, named.messages[0].primary.start, u64(59))
	testing.expect_value(t, named.messages[0].primary.end, u64(78))
	mixed: check_case
	mixed_result, mixed_ok := check_source(t, &mixed, "package main\nS :: struct { x: int }\nmain :: proc() {\n\ts: S\n\tt := type_info_of(s, T = S)\n\t_ = t\n\t_ = s\n}\n")
	if !mixed_ok {
		return
	}
	testing.expect_value(t, mixed_result.error, Check_Error.None)
	testing.expect_value(t, mixed_result.diagnostics, 1)
	testing.expect_value(t, mixed.messages[0].code, "SEM013")
	testing.expect_value(t, mixed.messages[0].message, "Mixture of 'field = value' and value elements in a builtin call is not allowed")
	testing.expect_value(t, mixed.messages[0].primary.start, u64(81))
	testing.expect_value(t, mixed.messages[0].primary.end, u64(86))
	valued: check_case
	valued_result, valued_ok := check_source(t, &valued, "package main\nmain :: proc() {\n\tx := 1\n\tt := type_info_of(x)\n\t_ = t\n\t_ = x\n}\n")
	if !valued_ok {
		return
	}
	testing.expect_value(t, valued_result.error, Check_Error.None)
	testing.expect_value(t, valued_result.diagnostics, 1)
	testing.expect_value(t, valued.messages[0].code, "SEM013")
	testing.expect_value(t, valued.messages[0].message, "Expected a type or typeid for 'type_info_of'")
	testing.expect_value(t, valued.messages[0].primary.start, u64(57))
	testing.expect_value(t, valued.messages[0].primary.end, u64(58))
	nothing: check_case
	nothing_result, nothing_ok := check_source(t, &nothing, "package main\nmain :: proc() {\n\tt := type_info_of(nil)\n\t_ = t\n}\n")
	if !nothing_ok {
		return
	}
	testing.expect_value(t, nothing_result.error, Check_Error.None)
	testing.expect_value(t, nothing_result.diagnostics, 1)
	testing.expect_value(t, nothing.messages[0].code, "SEM013")
	testing.expect_value(t, nothing.messages[0].message, "Expected a type or typeid for 'type_info_of'")
	testing.expect_value(t, nothing.messages[0].primary.start, u64(49))
	testing.expect_value(t, nothing.messages[0].primary.end, u64(52))
}

@(test)
body_type_info_gates :: proc(t: ^testing.T) {
	// Void and multi-result calls gate at the argument span.
	voided: check_case
	voided_result, voided_ok := check_source(t, &voided, "package main\nfoo :: proc() {}\nmain :: proc() {\n\tt := type_info_of(foo())\n\t_ = t\n}\n")
	if !voided_ok {
		return
	}
	testing.expect_value(t, voided_result.error, Check_Error.None)
	testing.expect_value(t, voided_result.diagnostics, 1)
	testing.expect_value(t, voided.messages[0].code, "SEM015")
	testing.expect_value(t, voided.messages[0].message, "'foo()' call does not return a value and cannot be used as a value")
	testing.expect_value(t, voided.messages[0].primary.start, u64(66))
	testing.expect_value(t, voided.messages[0].primary.end, u64(71))
	multi: check_case
	multi_result, multi_ok := check_source(t, &multi, "package main\npair :: proc() -> (int, int) {\nreturn 1, 2\n}\nmain :: proc() {\n\tt := type_info_of(pair())\n\t_ = t\n}\n")
	if !multi_ok {
		return
	}
	testing.expect_value(t, multi_result.error, Check_Error.None)
	testing.expect_value(t, multi_result.diagnostics, 1)
	testing.expect_value(t, multi.messages[0].code, "SEM015")
	testing.expect_value(t, multi.messages[0].message, "2-valued expression found where single value expected")
	testing.expect_value(t, multi.messages[0].primary.start, u64(94))
	testing.expect_value(t, multi.messages[0].primary.end, u64(100))
	missed: check_case
	missed_result, missed_ok := check_source(t, &missed, "package main\nmain :: proc() {\n\tt := type_info_of(ZZZ)\n\t_ = t\n}\n")
	if !missed_ok {
		return
	}
	testing.expect_value(t, missed_result.error, Check_Error.None)
	testing.expect_value(t, missed_result.diagnostics, 1)
	testing.expect_value(t, missed.messages[0].code, "SEM025")
	testing.expect_value(t, missed.messages[0].message, "Undeclared name: ZZZ")
	testing.expect_value(t, missed.messages[0].primary.start, u64(49))
	testing.expect_value(t, missed.messages[0].primary.end, u64(52))
	// Answers carry the hidden `^Type_Info` goal.
	goal: check_case
	goal_result, goal_ok := check_source(t, &goal, "package main\nS :: struct { x: int }\nmain :: proc() {\n\ts: string = type_info_of(S)\n\t_ = s\n}\n")
	if !goal_ok {
		return
	}
	testing.expect_value(t, goal_result.error, Check_Error.None)
	testing.expect_value(t, goal_result.diagnostics, 1)
	testing.expect_value(t, goal.messages[0].code, "SEM016")
	testing.expect_value(t, goal.messages[0].message, "Cannot assign value 'type_info_of(S)' of type '^Type_Info' to 'string' in a variable declaration")
	testing.expect_value(t, goal.messages[0].primary.start, u64(66))
	testing.expect_value(t, goal.messages[0].primary.end, u64(81))
}

@(test)
body_type_info_require :: proc(t: ^testing.T) {
	// Bare queries report result-use at the call span.
	bare: check_case
	bare_result, bare_ok := check_source(t, &bare, "package main\nS :: struct { x: int }\nmain :: proc() {\n\ttype_info_of(S)\n}\n")
	if !bare_ok {
		return
	}
	testing.expect_value(t, bare_result.error, Check_Error.None)
	testing.expect_value(t, bare_result.diagnostics, 1)
	testing.expect_value(t, bare.messages[0].code, "SEM032")
	testing.expect_value(t, bare.messages[0].message, "'type_info_of' requires that its results must be handled")
	testing.expect_value(t, bare.messages[0].primary.start, u64(54))
	testing.expect_value(t, bare.messages[0].primary.end, u64(69))
	// Parenthesized queries report at the parenthesis span.
	wrapped: check_case
	wrapped_result, wrapped_ok := check_source(t, &wrapped, "package main\nS :: struct { x: int }\nmain :: proc() {\n\t(type_info_of(S))\n}\n")
	if !wrapped_ok {
		return
	}
	testing.expect_value(t, wrapped_result.error, Check_Error.None)
	testing.expect_value(t, wrapped_result.diagnostics, 1)
	testing.expect_value(t, wrapped.messages[0].code, "SEM032")
	testing.expect_value(t, wrapped.messages[0].message, "'type_info_of' requires that its results must be handled")
	testing.expect_value(t, wrapped.messages[0].primary.start, u64(54))
	testing.expect_value(t, wrapped.messages[0].primary.end, u64(71))
	// Deferred queries report the same way.
	deferred: check_case
	deferred_result, deferred_ok := check_source(t, &deferred, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tdefer type_info_of(S)\n}\n")
	if !deferred_ok {
		return
	}
	testing.expect_value(t, deferred_result.error, Check_Error.None)
	testing.expect_value(t, deferred_result.diagnostics, 1)
	testing.expect_value(t, deferred.messages[0].code, "SEM032")
	testing.expect_value(t, deferred.messages[0].message, "'type_info_of' requires that its results must be handled")
	testing.expect_value(t, deferred.messages[0].primary.start, u64(60))
	testing.expect_value(t, deferred.messages[0].primary.end, u64(75))
	// Assigned results never report.
	used: check_case
	used_result, used_ok := check_source(t, &used, "package main\nS :: struct { x: int }\nmain :: proc() {\n\tt := type_info_of(S)\n\t_ = t\n}\n")
	if !used_ok {
		return
	}
	testing.expect_value(t, used_result.error, Check_Error.None)
	testing.expect_value(t, used_result.diagnostics, 0)
}

@(test)
body_convert_distinct_base_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nD :: distinct string\nmain :: proc() {\n\td: D\n\t_ = string(d);\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
	back: check_case
	back_result, back_ok := check_source(t, &back, "package main\nD :: distinct string\nmain :: proc() {\n\ts: string\n\t_ = D(s);\n}\n")
	if !back_ok {
		return
	}
	testing.expect_value(t, back_result.error, Check_Error.None)
	testing.expect_value(t, back_result.diagnostics, 0)
}

@(test)
body_composite_paren_undeclared :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\t_ = (Foo){ 1 };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, invalid type cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(35))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
	testing.expect_value(t, c.messages[1].code, "SEM025")
	testing.expect_value(t, c.messages[1].message, "Undeclared name: Foo")
	testing.expect_value(t, c.messages[1].primary.start, u64(36))
	testing.expect_value(t, c.messages[1].primary.end, u64(39))
}

@(test)
body_composite_self_selector :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nS :: struct { x: int }\nmain :: proc() {\n\t_ = main.S{ x = 1 };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'S' is not declared by 'main'")
	testing.expect_value(t, c.messages[0].primary.start, u64(58))
	testing.expect_value(t, c.messages[0].primary.end, u64(64))
}

@(test)
body_select_procedure_member :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\np :: proc() {}\nmain :: proc() {\n\t_ = p.S;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM011")
	testing.expect_value(t, c.messages[0].message, "'S' is not declared by 'p'")
	testing.expect_value(t, c.messages[0].primary.start, u64(50))
	testing.expect_value(t, c.messages[0].primary.end, u64(53))
}

@(test)
body_alias_any_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: any\nmain :: proc() {\n\tx: A\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM031")
	testing.expect_value(t, c.messages[0].message, "'any' cannot be aliased")
	testing.expect_value(t, c.messages[0].primary.start, u64(18))
	testing.expect_value(t, c.messages[0].primary.end, u64(21))
}

@(test)
body_alias_typeid_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nT :: typeid\nmain :: proc() {\n\tx: T\n\t_ = x;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM031")
	testing.expect_value(t, c.messages[0].message, "'typeid' cannot be aliased")
	testing.expect_value(t, c.messages[0].primary.start, u64(18))
	testing.expect_value(t, c.messages[0].primary.end, u64(24))
}

@(test)
body_cstring_head_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\ts: cstring\n\t_ = cstring{ s };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM027")
	testing.expect_value(t, c.messages[0].message, "Illegal compound literal, cstring cannot be used as a compound literal with fields")
	testing.expect_value(t, c.messages[0].primary.start, u64(47))
	testing.expect_value(t, c.messages[0].primary.end, u64(59))
}

@(test)
body_var_head_span :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\n\tp: ^int\n\t_ = p{ nil };\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].code, "SEM025")
	testing.expect_value(t, c.messages[0].message, "'p' used as a type when not a type")
	testing.expect_value(t, c.messages[0].primary.start, u64(44))
	testing.expect_value(t, c.messages[0].primary.end, u64(45))
}

@(test)
body_unary_set_complement_clean :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: enum { X, Y }\nmain :: proc() {\n\ts: bit_set[A]\n\t_ = ~s;\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
proc_convention_unknown_reports_literal :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc \"bogus\" (x: int) {\n}\nmain :: proc() {\nfoo(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Unknown procedure calling convention: '\"bogus\"'")
}

@(test)
proc_convention_none_body_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc \"none\" (x: int) {\n}\nmain :: proc() {\nfoo(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Procedures with the calling convention \"none\" are not allowed a body")
}

@(test)
file_init_signature_reports_resolved_shape :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nA :: int\n@(init)\nfoo :: proc(x: A) {\n}\nmain :: proc() {\nfoo(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "@(init) procedures must have a signature type with no parameters nor results, got proc(int)")
}

@(test)
file_init_contextless_empty_passes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\n@(init)\nfoo :: proc \"contextless\" () {\n}\nmain :: proc() {\nfoo()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}

@(test)
file_fini_signature_reports_shape :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\n@(fini)\nfoo :: proc(x: int) {\n}\nmain :: proc() {\nfoo(1)\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "@(fini) procedures must have a signature type with no parameters nor results, got proc(int)")
}

@(test)
proc_convention_type_alias_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nCallback :: proc \"bogus\" ()\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Unknown procedure calling convention: '\"bogus\"'")
}

@(test)
proc_convention_annotation_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nmain :: proc() {\nf : proc \"bogus\" ()\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Unknown procedure calling convention: '\"bogus\"'")
}

@(test)
proc_convention_nested_reports_each :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nfoo :: proc(cb: proc \"outer\" (x: proc \"inner\" ())) {\n}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 2)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Unknown procedure calling convention: '\"outer\"'")
	testing.expect_value(t, c.messages[1].message, "Syntax Error: Unknown procedure calling convention: '\"inner\"'")
}

@(test)
proc_convention_generic_reports :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: $T, cb: proc \"bogus\" (x: T)) {\n}\nmain :: proc() {\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	testing.expect_value(t, c.messages[0].message, "Syntax Error: Unknown procedure calling convention: '\"bogus\"'")
}

@(test)
proc_convention_escaped_type_passes :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nCallback :: proc \"c\\x64ecl\" ()\nmain :: proc() {\nf : Callback\n}\n")
	if !ok {
		return
	}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 0)
}
