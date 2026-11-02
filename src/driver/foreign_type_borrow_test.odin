package driver

import "core:testing"

import "../source"
import "../lexer"
import "../parser"
import "../syntax"

@(test)
foreign_type_retention_matches_standalone_checking :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nforeign import libc \"system:c\"\nforeign libc { x: int; y: ^int; z: [2]int; f :: proc(x: int) -> int --- }\nmain :: proc() { _ = x; _ = f(1) }\n",
		"package main\nforeign libc { x: int; f :: proc() --- }\nforeign import libc \"system:c\"\nmain :: proc() { _ = x; _ = f }\n",
		"package main\nforeign import c \"system:c\"\nwhen true { @() foreign c { x: int } }\nwhen false do foreign c { y: int }\nmain :: proc() { _ = x }\n",
		"package main\nwhen true { foreign { x: Missing } } else { foreign { x: int } }\nmain :: proc() { _ = x }\n",
		"package main\nforeign libc { x: Missing }\nforeign import libc \"system:c\"\nmain :: proc() { _ = x }\n",
		"package main\nfake :: 1\nforeign fake { x: Missing }\nmain :: proc() { _ = x; _ = bad }\n",
		"package main\nforeign missing { x: Missing }\nmain :: proc() { _ = x }\n",
		"package main\nforeign fake { x: int }\nforeign { fake: int }\nmain :: proc() { _ = x; _ = fake }\n",
		"package main\nforeign fake { x: int }\nforeign { when FLAG { fake: int } }\nFLAG :: true\nmain :: proc() { _ = x; _ = fake }\n",
		"package main\nforeign fake { fake: int; x: int }\nmain :: proc() { _ = x; _ = fake }\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { libc := 1; foreign libc { x: int }; _ = libc; _ = x }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { _ = libc }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nx: libc\nmain :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\na :: b\nb :: libc\nmain :: proc() { _ = a }\n",
		"package main\nforeign import libc \"system:c\"\na :: libc\nforeign a { x: int }\nmain :: proc() { _ = x }\n",
		"package main\nforeign import libc \"system:c\"\na :: libc\nmain :: proc() { a := 1; _ = a }\n",
		"package main\nforeign import libc \"system:c\"\n@(foo) a :: libc\nmain :: proc() { _ = a }\n",
		"package main\nforeign import libc \"system:c\"\n@(private = missing) a :: libc\nmain :: proc() {}\n",
		"package main\np :: proc() {}\n@(foo) a :: (p)\nmain :: proc() {}\n",
		"package main\np :: proc() {}\n@(foo, private = \"package\") a :: (((p)))\nmain :: proc() { a() }\n",
		"package main\np :: proc() {}\n@(private = missing, foo = missing) a :: p\nmain :: proc() { a() }\n",
		"package main\nforeign import libc \"system:c\"\n@(private = \"file\") a :: libc\nmain :: proc() { _ = a }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\n@(foo, private = \"package\") a :: (((libc)))\nmain :: proc() {}\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { @(private = missing) a :: libc; _ = a }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { foreign a { x: int }; @(foo) a :: b; b :: libc }\naux :: proc() {}\n",
		"package main\np :: proc() {}\nmain :: proc() { @(private) a :: p; a() }\n",
		"package main\np :: proc() {}\nmain :: proc() { q :: p; r :: (q); r(1) }\n",
		"package main\np :: proc() {}\nmain :: proc() { q :: p; @(private = missing) a :: q; a() }\n",
		"package main\np :: proc() {}\nmain :: proc() { r(1); r :: q; q :: p }\n",
		"package main\np :: proc() {}\nmain :: proc() { @(foo) a :: q; q :: p; a() }\n",
		"package main\nmain :: proc() { q :: proc(x: int) {}; a :: q; a(\"s\") }\naux :: proc() {}\n",
		"package main\nmain :: proc() { q :: proc() { _ = missing }; a :: q; a(1) }\naux :: proc() {}\n",
		"package main\nmain :: proc() { a(1); a :: q; q :: proc() {} }\naux :: proc() {}\n",
		"package main\nmain :: proc() { q(1); q :: proc(x: Missing) {} }\naux :: proc() {}\n",
		"package main\nmain :: proc() { q :: proc(x: Missing) ---; q(1) }\naux :: proc() {}\n",
		"package main\nmain :: proc() { a(1); a :: b; b :: q; q :: proc() --- }\naux :: proc() {}\n",
		"package main\nmain :: proc() { { a(1); a :: b; b :: q; q :: proc() {} } }\naux :: proc() {}\n",
		"package main\nmain :: proc() { q :: proc() {}; { q(1); q :: proc(x: int) {} }; q() }\naux :: proc() {}\n",
		"package main\nmain :: proc() { defer { q(1); q :: proc() {} } }\naux :: proc() {}\n",
		"package main\nmain :: proc() { switch 1 { case 1: a(1); a :: q; q :: proc() {} } }\naux :: proc() {}\n",
		"package main\nU :: union {int, string}\nmain :: proc() { u: U = 1; switch q in u { case int: q(1); q :: proc() {}; case string: _ = q } }\n",
		"package main\nmain :: proc() { defer { switch 1 { case 1: q(1); q :: proc() {} } } }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { switch 1 { case 1: foreign a { x:int }; a :: libc; _ = x } }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { { foreign a { x:int }; a :: libc; _ = x } }\naux :: proc() {}\n",
		"package main\nmain :: proc() { q(1); q :: proc(x: Missing) --- }\naux :: proc() {}\n",
		"package main\nmain :: proc() { q(1); q :: proc \"bad\"(x: Missing) --- }\naux :: proc() {}\n",
		"package main\nmain :: proc() { when true { q :: proc(x: $T) --- } }\naux :: proc() {}\n",
		"package main\nq :: proc() ---\nmain :: proc() { q() }\n",
		"package main\nmain :: proc() { q := proc(x: Missing) ---; q(1) }\naux :: proc() {}\n",
		"package main\nmain :: proc() { _ = proc(x:int) #bounds_check --- }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { libc := 1; _ = libc }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { _ = a; a :: b; b :: libc }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { a :: libc; foreign a { x: int }; _ = x }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { a :: x; _ = a }\nx :: libc\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { a :: x; _ = a }\nx :: y\ny :: x\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { a :: libc; { a := 1; _ = a }; _ = a }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { a :: libc; when true { a :: 1 }; _ = a }\naux :: proc() {}\n",
		"package main\nforeign import libc \"system:c\"\nmain :: proc() { a :: 1; a :: libc; _ = a }\naux :: proc() {}\n",
		"package main\nmain :: proc() { foreign fake { x: int }; fake :: 1; _ = x; _ = fake }\naux :: proc() {}\n",
		"package main\nforeign libc { x: int }\nforeign import libc \"system:c\"\nforeign import libc \"system:c\"\nmain :: proc() { _ = x }\n",
		"package main\nforeign { x: Missing; f :: proc(x: Missing) --- }\nmain :: proc() {}\n",
		"package main\nforeign { x, y: int }\nmain :: proc() { _ = x; _ = y }\n",
		"package main\nforeign { x, y: Missing }\nmain :: proc() { _ = x; _ = y }\n",
		"package main\nforeign { x, y: T }\nT :: int\nmain :: proc() { _ = x; _ = y }\n",
		"package main\nforeign { x, x: ^[1/0]int }\nmain :: proc() { _ = x }\n",
		"package main\nforeign { f :: proc(x: int = 1) -> int ---; g :: proc(p: ^int) --- }\nmain :: proc() {}\n",
		"package main\nforeign { x: struct #align 16 {value: u8}; f :: proc(x: int) --- }\nmain :: proc() {}\n",
		"package main\nforeign { f :: proc(x: ^[1 / 0]int) ---; y: ^[1 / 0]int }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: int; g :: proc(x: int) -> int --- }; _ = x; _ = g(1) }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: Missing; g :: proc(x: Missing) --- }; _ = x }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: Missing; y: Other }; _ = x; _ = y }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { g :: proc(Missing: bool, a: Missing) --- }; _ = g }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { g :: proc(P: Missing, a: P) --- }; _ = g }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { g :: proc(int: int) --- }; _ = g }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: [2]int; g :: proc(p: ^int) -> int --- }; _ = x[3]; _ = g(nil) }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: ^[1 / 0]int; g :: proc(p: ^[1 / 0]int) --- }; _ = x }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: [(1 / 0) + (2 / 0)]int }; _ = x }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { @(link_name = \"native_x\") x: int; @(link_name = \"native_g\") g :: proc(p: ^int) -> int --- }; _ = x; _ = g(nil) }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { @(link_name = \"native_x\") x: Missing; @(link_name = \"native_g\") g :: proc(p: Missing) --- }; _ = x; _ = g }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { @(link_name = \"native_g\") g :: proc(x: int = false) --- }; g() }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { a, b, c, d, e: int }; _ = a; _ = b; _ = c; _ = d; _ = e }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { _, b: Missing }; _ = b }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { @(link_name = \"x\") a, b: Missing }; _ = a; _ = b }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { a, a: [1 / 0]int }; _ = a }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { g :: proc(a: [1 / 0]int, b: [2 / 0]int) --- }; _ = g }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { g :: proc(x: int = false) --- }; g() }\nmain :: proc() {}\n",
		"package main\nmain :: proc() { foreign { f :: proc(x: int = 1) --- }; _ = f }\naux :: proc() {}\n",
		"package main\nmain :: proc() { foreign { f :: proc(x: int = false) --- }; _ = f }\naux :: proc() {}\n",
		"package main\nmain :: proc() { foreign { f :: proc(x: int = missing) --- }; _ = f }\naux :: proc() {}\n",
		"package main\nmain :: proc() { z := 1; _ = z; foreign { f :: proc(#by_ptr x: int = 1) --- }; _ = f }\naux :: proc() {}\n",
		"package main\nf :: proc() { foreign { when true { x: int } }; _ = x }\nmain :: proc() {}\n",
		"package main\nf :: proc() { foreign { x: struct #align 16 {value: u8} } }\nmain :: proc() {}\n",
	}
	file_cases := 0
	for text in cases {
		old, current: check_case
		snapshot, source_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {continue}
		lexical, lex_error := lexer.scan(snapshot, current.raw[:], current.probe[:])
		if !testing.expect_value(t, lex_error, lexer.Error.None) {source.destroy_snapshot(&snapshot); continue}
		normalized, normalize_error := parser.normalize_input(snapshot, current.raw[:lexical.token_count], current.input[:], current.probe[:])
		if !testing.expect_value(t, normalize_error, parser.Input_Error.None) {source.destroy_snapshot(&snapshot); continue}
		tokens := current.input[:normalized.token_count]
		raw := current.raw[:lexical.token_count]
		outlined, outline_error := parser.outline(snapshot, tokens, current.scratch[:], lexical.has_errors || normalized.has_errors, current.outline[:], current.probe[:])
		if !testing.expect(t, outline_error == .None && !outlined.has_errors) {source.destroy_snapshot(&snapshot); continue}
		workspace, workspace_error := parser.create_expression_workspace(normalized.token_count, context.allocator)
		if !testing.expect_value(t, workspace_error, parser.Expression_Error.None) {source.destroy_snapshot(&snapshot); continue}
		parsed, parsed_ok := create_parsed_unit(context.allocator)
		if !testing.expect(t, parsed_ok) {parser.destroy_expression_workspace(&workspace); source.destroy_snapshot(&snapshot); continue}
		outcomes: [128]Unit_Outcome
		stack: [128]Unit_Pending
		discharged := discharge_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, false, workspace, current.nodes[:], current.probe[:], outcomes[:], stack[:], current.digits[:], current.strings[:], parsed)
		if !testing.expect(t, discharged.api_ok && discharged.complete && !discharged.has_errors) {
			destroy_parsed_unit(&parsed); parser.destroy_expression_workspace(&workspace); source.destroy_snapshot(&snapshot); continue
		}
		baseline := check_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, old.nodes[:], old.digits[:], old.strings[:], old.messages[:], old.labels[:], old.notes[:], old.pool[:])
		result := check_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, current.nodes[:], current.digits[:], current.strings[:], current.messages[:], current.labels[:], current.notes[:], current.pool[:], parsed)
		if discharged.diagnostics == 0 {testing.expect(t, baseline.declarations >= 2, text)}
		testing.expect_value(t, result.error, baseline.error)
		testing.expect_value(t, result.declarations, baseline.declarations)
		testing.expect_value(t, result.checked, baseline.checked)
		testing.expect_value(t, result.skipped, baseline.skipped)
		if testing.expect_value(t, result.diagnostics, baseline.diagnostics) {
			for i in 0..<result.diagnostics {
				a, b := current.messages[i], old.messages[i]
				testing.expect_value(t, a.code, b.code)
				testing.expect_value(t, a.severity, b.severity)
				testing.expect_value(t, a.primary, b.primary)
				testing.expect_value(t, a.message, b.message)
				testing.expect_value(t, a.help, b.help)
				if testing.expect_value(t, len(a.labels), len(b.labels)) {for j in 0..<len(a.labels) {testing.expect_value(t, a.labels[j], b.labels[j])}}
				if testing.expect_value(t, len(a.notes), len(b.notes)) {for j in 0..<len(a.notes) {testing.expect_value(t, a.notes[j], b.notes[j])}}
			}
		}
		file_nodes: [512]syntax.Node
		file, file_error := parser.parse_file(snapshot, tokens, workspace, false, file_nodes[:], current.probe[:])
		if file_error == .None && file.complete && !file.has_errors && file.diagnostic_count == 0 {
			file_owner, file_ok := create_parsed_unit(context.allocator)
			if testing.expect(t, file_ok) {
				file_case: check_case
				unit := unit_file(snapshot, tokens, raw, file_nodes[:file.node_count], current.probe[:], file_case.digits[:], file_case.strings[:], file_owner)
				if testing.expect(t, unit.api_ok && unit.complete && !unit.has_errors, text) {
					outline := parser.Outline_Result{file.node_count, 0, false}
					checked := check_unit(snapshot, tokens, raw, file_nodes[:file.node_count], outline, workspace, default_check_description(), context.allocator, file_case.nodes[:], file_case.digits[:], file_case.strings[:], file_case.messages[:], file_case.labels[:], file_case.notes[:], file_case.pool[:], file_owner)
					testing.expect(t, checked.error == baseline.error, text)
					testing.expect(t, checked.declarations == baseline.declarations, text)
					testing.expect(t, checked.checked == baseline.checked, text)
					testing.expect(t, checked.skipped == baseline.skipped, text)
					if testing.expect(t, checked.diagnostics == baseline.diagnostics, text) {
						for i in 0..<checked.diagnostics {
							a, b := file_case.messages[i], old.messages[i]
							testing.expect(t, a.code == b.code, text)
							testing.expect(t, a.severity == b.severity, text)
							testing.expect(t, a.primary == b.primary, text)
							testing.expect(t, a.message == b.message, text)
						}
					}
					file_cases += 1
				}
				destroy_parsed_unit(&file_owner)
			}
		}
		destroy_parsed_unit(&parsed)
		parser.destroy_expression_workspace(&workspace)
		source.destroy_snapshot(&snapshot)
	}
	testing.expect(t, file_cases > 10)
}
