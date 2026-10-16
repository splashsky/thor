package driver

import "../diagnostic"
import "core:testing"

@(private="package")
Search_Case :: struct {
	case_data:   Package_Case,
	imports:     [8]Package_Import,
	edges:       [8]Package_Edge,
	messages:    [8]diagnostic.Message,
	pool:        [256]u8,
	trail:       [8]int,
	scratch:     [256]u8,
	resolutions: [8]Search_Resolution,
	resolve_log: [8]diagnostic.Message,
	resolve_pool: [512]u8,
	assembled:   Package_Result,
}

@(private="package")
search_assemble :: proc(t: ^testing.T, c: ^Search_Case, path, text: string) -> bool {
	if !package_add_file(t, &c.case_data, path, text) {
		return false
	}
	c.assembled = assemble_package(
		c.case_data.files[:c.case_data.count],
		c.imports[:],
		c.edges[:],
		c.messages[:],
		c.pool[:],
		c.trail[:],
		c.scratch[:],
	)
	if !testing.expect(t, !c.assembled.has_errors) {
		return false
	}
	return true
}

@(private="package")
search_resolve :: proc(c: ^Search_Case, root: string, collections: []Search_Collection) -> Search_Summary {
	return resolve_imports(
		c.imports[:],
		c.assembled.imports,
		root,
		collections,
		c.resolutions[:],
		c.resolve_log[:],
		c.resolve_pool[:],
	)
}

@(private="package", require_results)
search_first_code :: proc(messages: []diagnostic.Message, count: int) -> string {
	if count == 0 {
		return ""
	}
	return messages[0].code
}

@(test)
relative_import_resolves_under_root :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"../lib\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "/pkg", nil)
	testing.expect_value(t, summary.resolved, 1)
	testing.expect_value(t, summary.unresolved, 0)
	testing.expect(t, !summary.has_errors)
	testing.expect_value(t, c.resolutions[0].kind, Search_Kind.Relative)
	testing.expect_value(t, c.resolutions[0].identity, "/lib")
	testing.expect_value(t, c.resolutions[0].name, "lib")
	testing.expect_value(t, c.resolutions[0].import_index, 0)
}

@(test)
dot_segments_clean_lexically :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"./sib/../other\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "/pkg", nil)
	testing.expect_value(t, summary.resolved, 1)
	testing.expect_value(t, c.resolutions[0].identity, "/pkg/other")
	testing.expect_value(t, c.resolutions[0].name, "other")
}

@(test)
escape_past_root_fails_closed :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"../../..\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "/pkg", nil)
	testing.expect_value(t, summary.resolved, 0)
	testing.expect_value(t, summary.unresolved, 1)
	testing.expect(t, summary.has_errors)
	testing.expect_value(t, c.resolutions[0].kind, Search_Kind.Invalid)
	testing.expect_value(t, search_first_code(c.resolve_log[:], summary.diagnostics), "PKG009")
}

@(test)
absolute_import_is_invalid :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"/abs/x\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "/pkg", nil)
	testing.expect_value(t, summary.unresolved, 1)
	testing.expect_value(t, c.resolutions[0].kind, Search_Kind.Invalid)
	testing.expect_value(t, search_first_code(c.resolve_log[:], summary.diagnostics), "PKG009")
}

@(test)
collection_import_resolves_under_collection :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"mine:mypkg/sub\"\nmain :: proc() {}\n") {
		return
	}
	collections := [1]Search_Collection{{"mine", "/coll/mine"}}
	summary := search_resolve(&c, "/pkg", collections[:])
	testing.expect_value(t, summary.resolved, 1)
	testing.expect_value(t, c.resolutions[0].kind, Search_Kind.Collection)
	testing.expect_value(t, c.resolutions[0].identity, "/coll/mine/mypkg/sub")
	testing.expect_value(t, c.resolutions[0].name, "sub")
}

@(test)
unknown_collection_reports_pkg008 :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"nope:p\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "/pkg", nil)
	testing.expect_value(t, summary.unresolved, 1)
	testing.expect_value(t, c.resolutions[0].kind, Search_Kind.Unknown_Collection)
	testing.expect_value(t, c.resolutions[0].identity, "")
	testing.expect_value(t, search_first_code(c.resolve_log[:], summary.diagnostics), "PKG008")
}

@(test)
invalid_collection_rests_report_pkg009 :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"mine:\"\nimport \"mine:a:b\"\nimport \"mine:/abs\"\nmain :: proc() {}\n") {
		return
	}
	collections := [1]Search_Collection{{"mine", "/coll/mine"}}
	summary := search_resolve(&c, "/pkg", collections[:])
	testing.expect_value(t, summary.resolved, 0)
	testing.expect_value(t, summary.unresolved, 3)
	testing.expect_value(t, summary.diagnostics, 3)
	for i in 0..<3 {
		testing.expect_value(t, c.resolutions[i].kind, Search_Kind.Invalid)
		testing.expect_value(t, c.resolve_log[i].code, "PKG009")
	}
}

@(test)
explicit_alias_wins_over_derived_name :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport q \"mine:mypkg\"\nmain :: proc() {}\n") {
		return
	}
	collections := [1]Search_Collection{{"mine", "/coll/mine"}}
	summary := search_resolve(&c, "/pkg", collections[:])
	testing.expect_value(t, summary.resolved, 1)
	testing.expect_value(t, c.resolutions[0].identity, "/coll/mine/mypkg")
	testing.expect_value(t, c.resolutions[0].name, "q")
}

@(test)
drive_qualified_bases_clean :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"../lib\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "C:/proj/pkg", nil)
	testing.expect_value(t, summary.resolved, 1)
	testing.expect_value(t, c.resolutions[0].identity, "C:/proj/lib")
	testing.expect_value(t, c.resolutions[0].name, "lib")
}

@(test)
empty_root_fails_relative_closed :: proc(t: ^testing.T) {
	c: Search_Case
	defer package_destroy_case(&c.case_data)
	if !search_assemble(t, &c, "pkg/a.odin", "package main\nimport \"../lib\"\nmain :: proc() {}\n") {
		return
	}
	summary := search_resolve(&c, "", nil)
	testing.expect_value(t, summary.resolved, 0)
	testing.expect_value(t, summary.unresolved, 1)
	testing.expect_value(t, search_first_code(c.resolve_log[:], summary.diagnostics), "PKG009")
}
