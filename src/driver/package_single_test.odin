package driver

import "core:testing"

@(test)
single_file_package_proof_rejects_unproven_inputs :: proc(t: ^testing.T) {
	cases := [?]struct {path, text: string, proven: bool}{
		{"pkg/main.odin", "package main\nmain :: proc() {}\n", true},
		{"pkg/other.odin", "package main\nmain :: proc() {}\n", true},
		{"pkg/other_linux.odin", "package main\nmain :: proc() {}\n", false},
		{"pkg/.hidden.odin", "package main\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "#+build ignore\npackage main\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "package main\nmain :: proc() { #assert(false) }\n", true},
		{"pkg/main.odin", "package main\nmain :: proc() { #bounds_check {} }\n", false},
		{"pkg/main.odin", "package main\nS :: bit_set[-3..=3; u8]\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "package main\nf :: proc(x: $T) {}\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "package main\nf :: proc(using x: int) {}\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "package main\nimport \"core:fmt\"\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "package main\nforeign import l \"system:c\"\nmain :: proc() {}\n", false},
		{"pkg/main.odin", "package main\nx :: 1\n", false},
		{"pkg/main.odin", "package main\nmain :: 4\n", false},
		{"pkg/main.odin", "package main\nmain :: proc(x: int) {}\n", false},
		{"pkg/main.odin", "package main\nmain :: proc() -> int { return 0 }\n", false},
	}
	for item in cases {
		c: Package_Case
		if package_add_file(t, &c, item.path, item.text) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == item.proven, item.text)
		}
		package_destroy_case(&c)
	}
}

@(test)
single_file_package_proof_fails_closed_on_invalid_inputs :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/main.odin", "package main\nmain :: proc() {}\n") {return}
	file := c.files[0]
	testing.expect(t, !single_file_package_proven(file, ""))
	testing.expect(t, !single_file_package_proven(file, ".other"))
	file.tokens = nil
	testing.expect(t, !single_file_package_proven(file, ".odin"))
	file = c.files[0]
	file.outline.node_count = len(file.nodes) + 1
	testing.expect(t, !single_file_package_proven(file, ".odin"))
}

@(test)
single_file_package_proof_literal_assertions :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, proven: bool}{
		{"package main\nmain :: proc() { #assert() }\n", true},
		{"package main\nmain :: proc() { #assert(condition = true) }\n", true},
		{"package main\nmain :: proc() { #assert(_ = true); #assert(true = false) }\n", true},
		{"package main\nmain :: proc() { #assert(value = false); #assert() }\n", true},
		{"package main\nmain :: proc() { #assert(condition = missing) }\n", false},
		{"package main\nmain :: proc() { #assert(a = true, b = false) }\n", false},
		{"package main\nmain :: proc() { #assert(/* ☃ */) }\n", false},
		{"package main\nmain :: proc() { #assert(condition /* ☃ */ = true) }\n", false},
		{"package main\nmain :: proc() { #assert(false /* ☃ */) }\n", false},
		{"package main\nmain :: proc() { #assert(\nfalse\n) }\n", false},
		{"package main\nmain :: proc() { #assert(true) }\n", true},
		{"package main\nmain :: proc() { #assert(false) }\n", true},
		{"package main\nmain :: proc() { #assert(true); #assert(false) }\n", true},
		{"package main\nmain :: proc() {\n#assert(true)\n#assert(false)\n}\n", true},
		{"package main\nmain :: proc() { #assert(true, \"x\") }\n", true},
		{"package main\nmain :: proc() { #assert(false, \"broken\") }\n", true},
		{"package main\nmain :: proc() { #assert(false, `broken`) }\n", true},
		{"package main\nmain :: proc() { #assert(false, \"x#y\") }\n", true},
		{"package main\nmain :: proc() { #assert(true, \"\"); #assert(false) }\n", true},
		{"package main\nmain :: proc() { #assert(false, \"x\\n\") }\n", false},
		{"package main\nmain :: proc() { #assert(false, \"☃\") }\n", false},
		{"package main\nmain :: proc() { #assert(false, `a\nb`) }\n", false},
		{"package main\nmain :: proc() { #assert(false, 42) }\n", false},
		{"package main\nmain :: proc() { #assert(false, \"x\" + \"y\") }\n", false},
		{"package main\nmain :: proc() { #assert(false, (\"x\")) }\n", false},
		{"package main\nmain :: proc() { #assert(..true) }\n", false},
		{"package main\nmain :: proc() { (#assert(false)) }\n", false},
		{"package main\nmain :: proc() { #assert(1 < 2) }\n", false},
		{"package main\nmain :: proc() { _ = #assert(true) }\n", false},
		{"package main\nmain :: proc() { return; #assert(false) }\n", false},
		{"package main\nmain :: proc() { if true { #assert(false) } }\n", false},
		{"package main\nx :: #assert(true)\nmain :: proc() {}\n", false},
		{"package main\nf :: proc() {}\nmain :: proc() { #assert(true) }\n", false},
		{"package main\nf :: proc() { #assert(false) }\nmain :: proc() {}\n", false},
		{"package main\nmain :: proc() { #bounds_check {} }\n", false},
	}
	for item in cases {
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", item.text) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == item.proven, item.text)
		}
		package_destroy_case(&c)
	}
}
