package driver

import "core:testing"

@(test)
array_bound_recovery_requires_unreferenced_name :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, unreferenced: bool}{
		{"package main\nx: [1/0]int\nmain :: proc() {}\n", true},
		{"package main\nx: [1/0]int\nmain :: proc() {x = {}}\n", false},
		{"package main\nx: [1/0]int\nmain :: proc() {_ = x}\n", false},
		{"package main\nx: [1/0]int\nmain :: proc() {x := 1; _ = x}\n", false},
		{"package main\nx: [1/0]int\nmain :: proc() {_ = p.x}\n", false},
		{"package main\nx: [1/0]int // x\nmain :: proc() {_ = \"x\"}\n", true},
	}
	for item in cases {
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", item.text) {
			file := c.files[0]
			state := Check_State{snapshot = file.snapshot, tokens = file.tokens}
			decl := Check_Decl{name = "x"}
			found := false
			for token in file.tokens {
				if token.kind == .Identifier && token.span.start == 13 {
					decl.name_span = token.span
					found = true
					break
				}
			}
			testing.expect(t, found, item.text)
			if found {
				testing.expect(t, check_decl_name_unreferenced(&state, decl) == item.unreferenced, item.text)
				decl.name = "not_declared"
				testing.expect(t, !check_decl_name_unreferenced(&state, decl), item.text)
			}
		}
		package_destroy_case(&c)
	}
}

@(test)
array_bound_recovery_empty_initializer_proof :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, empty: bool}{
		{"package main\nx: [1/0]int = {}\nmain :: proc() {}\n", true},
		{"package main\nx: [1/0]int = (({}))\nmain :: proc() {}\n", true},
		{"package main\nx: [1/0]int = {1}\nmain :: proc() {}\n", false},
		{"package main\nx: [1/0]int = [1]int{}\nmain :: proc() {}\n", false},
		{"package main\nx: [1/0]int = nil\nmain :: proc() {}\n", false},
	}
	for item in cases {
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", item.text) {
			file := c.files[0]
			state := Check_State{snapshot = file.snapshot, tokens = file.tokens}
			decl := Check_Decl{has_value = true}
			found := false
			for node in file.nodes[:file.outline.node_count] {
				if node.kind == .Value_Region {decl.value_range = node.tokens; found = true; break}
			}
			testing.expect(t, found, item.text)
			if found {testing.expect(t, check_decl_empty_composite(&state, decl) == item.empty, item.text)}
		}
		package_destroy_case(&c)
	}
}

@(test)
zero_array_unary_suggestion_attaches_to_bounds :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nx: [0]int = {!1}\nmain :: proc() {}\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {
		testing.expect_value(t, c.messages[0].message, "Index 0 is out of bounds (>= 0) for array literal")
		testing.expect_value(t, len(c.messages[0].notes), 3)
	}
}

@(test)
default_zero_array_unary_suggestion_is_not_nonconstant :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nf :: proc(x: [0]int = {!1}) {}\nmain :: proc() {}\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {
		testing.expect_value(t, c.messages[0].message, "Index 0 is out of bounds (>= 0) for array literal")
		testing.expect_value(t, len(c.messages[0].notes), 3)
	}
}
