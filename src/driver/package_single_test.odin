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
	testing.expect(t, !single_file_grammar_source_proven(file, ""))
	testing.expect(t, !single_file_package_proven(file, ".other"))
	testing.expect(t, !single_file_grammar_source_proven(file, ".other"))
	file.tokens = nil
	testing.expect(t, !single_file_package_proven(file, ".odin"))
	testing.expect(t, !single_file_grammar_source_proven(file, ".odin"))
	file = c.files[0]
	file.outline.node_count = len(file.nodes) + 1
	testing.expect(t, !single_file_package_proven(file, ".odin"))
}

@(test)
single_file_grammar_proof_does_not_authorize_semantics :: proc(t: ^testing.T) {
	cases := [?]struct {path, text: string, proven: bool}{
		{"pkg/main.odin", "package main\nx :: 1\n", true},
		{"pkg/main.odin", "package main\nmain :: proc() { #unroll for i in 0..<3 do\n_=i }\n", true},
		{"pkg/main_linux.odin", "package main\nx :: 1\n", false},
		{"pkg/.hidden.odin", "package main\nx :: 1\n", false},
		{"pkg/main.odin", "#+build ignore\npackage main\nx :: 1\n", false},
		{"pkg/main.odin", "package main\nimport \"core:fmt\"\n", false},
	}
	for item in cases {
		c: Package_Case
		if package_add_file(t, &c, item.path, item.text) {
			testing.expect(t, single_file_grammar_source_proven(c.files[0], ".odin") == item.proven, item.text)
		}
		package_destroy_case(&c)
	}
}

@(test)
single_file_package_proof_literal_assertions :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, proven: bool}{
		{"package main\nmain :: proc() { #assert(B); B :: false }\n", true},
		{"package main\nmain :: proc() { #assert(nil); nil :: false }\n", true},
		{"package main\nmain :: proc() { nil :: true; #assert(nil) }\n", true},
		{"package main\nmain :: proc() { #assert(nil); nil :: 1 }\n", false},
		{"package main\nmain :: proc() { B :: true; #assert(B) }\n", true},
		{"package main\nmain :: proc() { #assert(B); B :: true }\n", true},
		{"package main\nmain :: proc() { #assert(B); C :: false }\n", false},
		{"package main\nmain :: proc() { #assert(assert); assert :: false }\n", true},
		{"package main\nmain :: proc() { #assert(B); B := false }\n", false},
		{"package main\nmain :: proc() { #assert(B); B :: false; B :: true }\n", false},
		{"package main\nmain :: proc() { #assert(B, \"x\"); B :: false }\n", false},
		{"package main\nmain :: proc() { #assert(\tB); B :: false }\n", false},
		{"package main\nmain :: proc() { /* ☃ */ #assert(B); B :: false }\n", false},
		{"package main\nmain :: proc() { #assert(1) }\n", true},
		{"package main\nmain :: proc() { #assert(1, missing) }\n", true},
		{"package main\nmain :: proc() { #assert(1, 42) }\n", true},
		{"package main\nmain :: proc() { #assert(1, 'a') }\n", true},
		{"package main\nmain :: proc() { #assert(nil, missing) }\n", true},
		{"package main\nmain :: proc() { #assert(\t1) }\n", false},
		{"package main\nmain :: proc() { #assert(1,\tmissing) }\n", false},
		{"package main\nmain :: proc() { #assert(\ttrue) }\n", true},
		{"package main\nmain :: proc() { #assert(true, 42) }\n", false},
		{"package main\nmain :: proc() { #assert(false, missing) }\n", false},
		{"package main\nmain :: proc() { #assert(0x10, \"why\") }\n", true},
		{"package main\nmain :: proc() { #assert(nil) }\n", true},
		{"package main\nmain :: proc() { #assert(1.5) }\n", true},
		{"package main\nmain :: proc() { #assert(1e2) }\n", false},
		{"package main\nmain :: proc() { #assert(1E2) }\n", false},
		{"package main\nmain :: proc() { #assert(1e999) }\n", false},
		{"package main\nmain :: proc() { #assert(1e-999) }\n", false},
		{"package main\nmain :: proc() { #assert('a') }\n", true},
		{"package main\nmain :: proc() { #assert(\"hello\") }\n", true},
		{"package main\nmain :: proc() { #assert(`raw`) }\n", true},
		{"package main\nmain :: proc() { #assert(1i) }\n", false},
		{"package main\nmain :: proc() { #assert(\"x\\n\") }\n", false},
		{"package main\nmain :: proc() { #assert(\"☃\") }\n", false},
		{"package main\nmain :: proc() { #assert(name = 1) }\n", false},
		{"package main\nmain :: proc() { #assert(1, name = true) }\n", false},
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
		{"package main\nmain :: proc() { #assert(true, \"\"\"\ntext\n\"\"\") }\n", true},
		{"package main\nmain :: proc() { #assert(false, \"\"\"\n\n\"\"\") }\n", true},
		{"package main\nmain :: proc() { #assert(false, ```\r\ntext\r\n```) }\n", true},
		{"package main\nmain :: proc() { #assert(false, \"\"\"\ntext\n\"\"\"); _ := missing }\n", false},
		{"package main\nmain :: proc() { #assert(false, \"\"\"\ntext\n\"\"\" + missing) }\n", false},
		{"package main\nmain :: proc() { #assert(false, \"x#y\") }\n", true},
		{"package main\nmain :: proc() { #assert(true, \"\"); #assert(false) }\n", true},
		{"package main\nmain :: proc() { #assert(false, \"x\\n\") }\n", false},
		{"package main\nmain :: proc() { #assert(false, \"☃\") }\n", false},
		{"package main\nmain :: proc() { #assert(false, `a\nb`) }\n", false},
		{"package main\nmain :: proc() { #assert(false, 42) }\n", false},
		{"package main\nmain :: proc() { #assert(false, \"x\" + \"y\") }\n", false},
		{"package main\nmain :: proc() { #assert(false, (\"x\")) }\n", true},
		{"package main\nmain :: proc() { #assert(true, ((`x`))) }\n", true},
		{"package main\nmain :: proc() { #assert(true, (missing)) }\n", false},
		{"package main\nmain :: proc() { #assert(true, (\"x\" + \"y\")) }\n", false},
		{"package main\nmain :: proc() { #assert(..true) }\n", false},
		{"package main\nmain :: proc() { (#assert(false)) }\n", false},
		{"package main\nmain :: proc() { #assert(1 < 2) }\n", false},
		{"package main\nmain :: proc() { #assert(1 == 2) }\n", true},
		{"package main\nmain :: proc() { #assert(2 != 1) }\n", true},
		{"package main\nmain :: proc() { #assert(1==2) }\n", false},
		{"package main\nmain :: proc() { #assert(10 == 2) }\n", false},
		{"package main\nmain :: proc() { #assert(1 == x) }\n", false},
		{"package main\nmain :: proc() { x := 1; #assert(x == 1, missing) }\n", true},
		{"package main\nmain :: proc() { x := 9; #assert(x != 0) }\n", true},
		{"package main\nmain :: proc() { x := 1; #assert(x == 2, \"message\") }\n", true},
		{"package main\nmain :: proc() { x := 10; #assert(x == 1) }\n", false},
		{"package main\nmain :: proc() { x := 1; #assert(x==1) }\n", false},
		{"package main\nmain :: proc() { x := 1; #assert(y == 1) }\n", false},
		{"package main\nmain :: proc() { x := 1; #assert(x < 1) }\n", false},
		{"package main\nmain :: proc() { x := 1; #assert(x == 1); x = 2 }\n", false},
		{"package main\nmain :: proc() { x := 1; #assert(x == 1, \"x\\n\") }\n", false},
		{"package main\nmain :: proc() { nil := 1; #assert(nil == 1) }\n", false},
		{"package main\nmain :: proc() { x: int = #assert(true); _ = x }\n", true},
		{"package main\nmain :: proc() { x: int = #assert(true, \"ok\"); _ = x }\n", true},
		{"package main\nmain :: proc() { x: int = #assert(false); _ = x }\n", false},
		{"package main\nmain :: proc() { x: bool = #assert(true); _ = x }\n", false},
		{"package main\nmain :: proc() { x: int = #assert(true, missing); _ = x }\n", false},
		{"package main\nmain :: proc() { x: int = #assert(true); _ = y }\n", false},
		{"package main\nmain :: proc() { x: int = #assert(true, \"x\\n\"); _ = x }\n", false},
		{"package main\nmain :: proc() { _ = #assert }\n", true},
		{"package main\nmain :: proc() { _ = #assert; }\n", true},
		{"package main\nmain :: proc() { _ = #assert; _ = 1 }\n", false},
		{"package main\nmain :: proc() { x = #assert }\n", false},
		{"package main\nmain :: proc() { _ = #other }\n", false},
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

@(test)
single_file_package_proof_limits_nonboolean_condition_length :: proc(t: ^testing.T) {
	lengths := [?]int{1024, 1025}
	for length in lengths {
		text: [1100]u8
		at := copy(text[:], "package main\nmain :: proc() { #assert(")
		for i in 0..<length {text[at + i] = '9'}
		at += length
		at += copy(text[at:], ") }\n")
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", string(text[:at])) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == (length == 1024))
		}
		package_destroy_case(&c)
	}
}

@(test)
single_file_package_proof_limits_local_assert_name_length :: proc(t: ^testing.T) {
	lengths := [?]int{1024, 1025}
	for length in lengths {
		text: [2200]u8
		at := copy(text[:], "package main\nmain :: proc() { #assert(")
		for i in 0..<length {text[at + i] = 'x'}
		at += length
		at += copy(text[at:], "); ")
		for i in 0..<length {text[at + i] = 'x'}
		at += length
		at += copy(text[at:], " :: false }\n")
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", string(text[:at])) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == (length == 1024))
		}
		package_destroy_case(&c)
	}
}

@(test)
single_file_package_proof_parameter_prefix :: proc(t: ^testing.T) {
	cases := [?]struct {text: string, proven: bool}{
		{"package main\nf :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p := 0) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p := false) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p := true) {}\nmain :: proc() {}\n", true},
		{"package main\nfalse :: ^int\nf :: proc(#no_alias p := false) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p := (true)) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#any_int p := 9) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_capture p := 10) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p := nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p := nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p := nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_capture p := nil) {}\nmain :: proc() {}\n", true},
		{"package main\nnil :: ^int\nf :: proc(#no_alias p := nil) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p := (nil)) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p := 1) { _ = missing }\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#no_alias p := 1)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#no_alias p: int)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#no_alias int)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#by_ptr ^int)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#no_alias ^int)\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias int) {}\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#no_alias Missing)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#any_int T)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#no_alias int, bool)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#by_ptr p: ^int)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#no_alias p: ^int)\nmain :: proc() {}\n", true},
		{"package main\nP :: ^int\nT :: proc(#no_alias p: P)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#no_alias p: Missing)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#any_int p: T)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#no_alias p: ^T)\nmain :: proc() {}\n", false},
		{"package main\nT :: proc(#no_alias p: int = 0)\nmain :: proc() {}\n", false},
		{"package main\nworker :: proc(#no_alias q: int) {}\nmain :: proc() {}\n", true},
		{"package main\nmain :: proc() {}\nf :: proc(#by_ptr p: bool) {}\n", true},
		{"package main\nf :: proc(#no_capture p: ^int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: []int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: [^]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p: proc()) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_capture p: typeid) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [2]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [0]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [9]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [10]int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#any_int p: [0x2]int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#any_int p: [dynamic]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [dynamic]^int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [dynamic][dynamic]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [dynamic]bool) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [dynamic]^f32) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [dynamic]Missing) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#any_int p: [dynamic][dynamic]^int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: [dynamic]int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p: [dynamic]^int) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_capture [dynamic][dynamic]bool)\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: [dynamic]Missing) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#by_ptr p: [dynamic]int) { _ = missing }\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#any_int p: f) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: ^f) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: []f) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p: [^]f) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [2]f) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int f: f) {}\nmain :: proc() {}\n", true},
		{"package main\nu8 :: proc(#any_int x: u8) {}\nmain :: proc() {}\n", true},
		{"package main\nuint :: proc(#any_int x: uint) {}\nmain :: proc() {}\n", true},
		{"package main\nf1 :: proc(#any_int x: f1) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: [^]rawptr) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: proc(int)) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#any_int p: i32) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: Unknown) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#unknown p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int = 0) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p: bool = false) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_capture p: ^int = nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: []int = 1) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: [^]int = true) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: [2]int = false) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: proc() = nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: string = 0) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: rawptr = nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: [3]int = 1) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: i32 = 1) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p: b32 = false) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: f32 = 0) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: uintptr = 9) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_capture p: cstring = nil) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr p: any = true) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#no_alias p: u8 = 1) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: typeid = 1) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#any_int p: typeid = nil) {}\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#no_alias p: typeid = 1)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#by_ptr p: typeid = nil)\nmain :: proc() {}\n", true},
		{"package main\nT :: proc(#no_alias p: int = 1)\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: ^typeid = nil) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: typeid = missing) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: typeid = (nil)) {}\nmain :: proc() {}\n", false},
		{"package main\nP :: ^int\nf :: proc(#no_alias p: P = nil) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int = 0.0) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int = (0)) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int = 10) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int = nil) { _ = missing }\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int) { _ = missing }\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int) {}\nmain :: proc() { _ = missing }\n", false},
		{"package main\nf :: proc(#no_alias p: int) {}\nx :: 1\nmain :: proc() {}\n", false},
		{"package main\nD :: distinct rawptr\nP :: distinct ^int\nU :: union {^int, rawptr}\nT :: ^int\nf :: proc(#no_alias p: string) {}\nmain :: proc() {}\n", true},
		{"package main\nmain :: proc() {}\nf :: proc(#by_ptr p: ^int) {}\nT :: ^int\n", true},
		{"package main\nT :: ^int\nT :: ^int\nf :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nstring :: ^int\nf :: proc(#no_alias p: string) {}\nmain :: proc() {}\n", false},
		{"package main\nT :: ^Missing\nf :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nT :: distinct any\nf :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nT :: union {^int, string}\nf :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nT :: ^int\nf :: proc(#no_alias p: T) {}\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr T: T) {}\nT :: ^int\nmain :: proc() {}\n", true},
		{"package main\nf :: proc(#by_ptr T: T) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#by_ptr p: D) {}\nD :: distinct rawptr\nmain :: proc() {}\n", true},
		{"package main\nU :: union {^int, rawptr}\nf :: proc(#no_capture p: U) {}\nmain :: proc() {}\n", true},
		{"package main\nT :: ^int\nf :: proc(#no_alias p: ^T) {}\nmain :: proc() {}\n", false},
		{"package main\nT :: ^int\nf :: proc(#no_alias p: Missing) {}\nmain :: proc() {}\n", false},
		{"package main\nint :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias int: int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias arg: int) {}\nmain :: proc() {}\n", true},
		{"package main\ncontext :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: $T) {}\nmain :: proc() {}\n", false},
		{"package main\nf :: proc(#no_alias p: int) {}\nmain :: proc() { #assert(true) }\n", false},
		{"package main\n/* ☃ */ f :: proc(#no_alias p: int) {}\nmain :: proc() {}\n", false},
	}
	for item in cases {
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", item.text) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == item.proven, item.text)
		}
		package_destroy_case(&c)
	}
}

@(test)
single_file_package_proof_parameter_prefix_name_limit :: proc(t: ^testing.T) {
	lengths := [?]int{64, 65}
	for length in lengths {
		text: [200]u8
		at := copy(text[:], "package main\nf :: proc(#no_alias ")
		for i in 0..<length {text[at + i] = 'x'}
		at += length
		at += copy(text[at:], ": int) {}\nmain :: proc() {}\n")
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", string(text[:at])) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == (length == 64))
		}
		package_destroy_case(&c)
	}
}

@(test)
single_file_package_proof_parameter_prefix_support_limit :: proc(t: ^testing.T) {
	counts := [?]int{16, 17}
	for count in counts {
		text: [512]u8
		at := copy(text[:], "package main\n")
		for i in 0..<count {
			text[at] = 'A' + u8(i)
			at += 1
			at += copy(text[at:], " :: ^int\n")
		}
		at += copy(text[at:], "f :: proc(#no_alias p: int) {}\nmain :: proc() {}\n")
		c: Package_Case
		if package_add_file(t, &c, "pkg/main.odin", string(text[:at])) {
			testing.expect(t, single_file_package_proven(c.files[0], ".odin") == (count == 16))
		}
		package_destroy_case(&c)
	}
}
