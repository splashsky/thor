package driver

import "../source"
import "../lexer"
import "../parser"
import "../syntax"
import "../diagnostic"
import "core:testing"

@(private="package")
Package_Case :: struct {
	snapshots: [3]source.Snapshot,
	raw:       [3][256]lexer.Token,
	tokens:    [3][256]parser.Input_Token,
	nodes:     [3][512]syntax.Node,
	messages:  [3][128]diagnostic.Message,
	notes:     [3][128]string,
	scratch:   [3][256]syntax.Token_Index,
	parse_text: [3][8192]u8,
	files:     [3]Package_File,
	count:     int,
}

@(private="package", require_results)
package_add_file :: proc(t: ^testing.T, c: ^Package_Case, path, text: string) -> bool {
	if !testing.expect(t, c.count < len(c.files)) {
		return false
	}
	i := c.count
	snapshot, source_error := source.create_snapshot(source.File_ID(i + 1), path, text, context.allocator)
	if !testing.expect_value(t, source_error, source.Error.None) {
		return false
	}
	c.snapshots[i] = snapshot
	lexical, lexical_error := lexer.scan(snapshot, c.raw[i][:], c.messages[i][:])
	if !testing.expect_value(t, lexical_error, lexer.Error.None) {
		return false
	}
	input, input_error := parser.normalize_input(snapshot, c.raw[i][:lexical.token_count], c.tokens[i][:], c.messages[i][:])
	if !testing.expect_value(t, input_error, parser.Input_Error.None) {
		return false
	}
	outlined, outline_error := parser.parse_file(snapshot, c.raw[i][:lexical.token_count], c.tokens[i][:input.token_count], c.nodes[i][:], c.messages[i][:], c.notes[i][:], c.parse_text[i][:], decode_parser_text, context.allocator)
	if !testing.expect_value(t, outline_error, parser.Expression_Error.None) {
		return false
	}
	c.files[i] = Package_File{path, snapshot, c.tokens[i][:input.token_count], c.raw[i][:lexical.token_count], c.nodes[i][:], outlined, lexical.has_errors || input.has_errors}
	c.count += 1
	return true
}

@(private="package")
package_destroy_case :: proc(c: ^Package_Case) {
	for i in 0..<c.count {
		source.destroy_snapshot(&c.snapshots[i])
	}
}

@(private="package", require_results)
package_first_code :: proc(messages: []diagnostic.Message, count: int) -> string {
	if count == 0 {
		return ""
	}
	return messages[0].code
}

@(test)
package_file_inspection_collects_imports_without_checker_policy :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \".\"\nimport \".\"\n") {return}
	imports: [4]Package_Import
	messages: [4]diagnostic.Message
	pool: [64]u8
	result := inspect_package_file(c.files[0], imports[:], messages[:], pool[:])
	testing.expect_value(t, result.name, "main")
	testing.expect_value(t, result.imports, 2)
	testing.expect_value(t, result.diagnostics, 0)
	testing.expect(t, !result.capacity_exceeded && !result.has_errors)
	testing.expect_value(t, imports[0].path, ".")
	testing.expect_value(t, imports[1].path, ".")
}

@(test)
package_file_inspection_normalizes_import_path :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \"  core:fmt  \"\n") {return}
	imports: [2]Package_Import
	messages: [2]diagnostic.Message
	pool: [64]u8
	result := inspect_package_file(c.files[0], imports[:], messages[:], pool[:])
	if testing.expect_value(t, result.imports, 1) {
		testing.expect_value(t, imports[0].path, "core:fmt")
	}
}

@(test)
package_inputs_collect_names_imports_and_order :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \"core:fmt\"\nimport f \"./sub\"\nmain :: proc() {}\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "package main\nimport \"core:strings\"\nhelper :: proc() {}\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, !result.capacity_exceeded)
	testing.expect_value(t, result.name, "main")
	testing.expect_value(t, result.files, 2)
	testing.expect_value(t, result.imports, 3)
	testing.expect_value(t, result.edges, 0)
	testing.expect_value(t, imports[0].path, "core:fmt")
	testing.expect(t, !imports[0].has_alias)
	testing.expect_value(t, imports[1].path, "./sub")
	testing.expect(t, imports[1].has_alias)
	testing.expect_value(t, imports[1].alias, "f")
	testing.expect_value(t, imports[2].path, "core:strings")
	testing.expect_value(t, imports[1].file, 0)
	testing.expect_value(t, imports[2].file, 1)
}

@(test)
duplicate_explicit_aliases_collide :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport f \"core:fmt\"\nimport f \"core:strings\"\nmain :: proc() {}\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, result.has_errors)
	testing.expect_value(t, package_first_code(messages[:], result.diagnostics), "PKG002")
	testing.expect_value(t, imports[0].alias, "f")
	testing.expect_value(t, imports[1].alias, "f")
}

@(test)
duplicate_unnamed_paths_collide :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \"core:fmt\"\nimport \"core:fmt\"\nmain :: proc() { fmt.println() }\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, result.has_errors)
	testing.expect_value(t, package_first_code(messages[:], result.diagnostics), "PKG003")
}

@(test)
same_path_with_distinct_aliases_is_allowed :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport f \"core:fmt\"\nimport g \"core:fmt\"\nimport \"core:strings\"\nmain :: proc() {}\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.imports, 3)
	testing.expect(t, imports[0].has_alias && imports[1].has_alias)
	testing.expect(t, !imports[2].has_alias)
}

@(test)
package_name_mismatch_fails :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nmain :: proc() {}\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "package helper\nhelper_proc :: proc() {}\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, result.has_errors)
	testing.expect_value(t, package_first_code(messages[:], result.diagnostics), "PKG001")
	testing.expect_value(t, result.name, "main")
}

@(test)
import_cycles_fail :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \"./sub\"\nmain :: proc() {}\n") {return}
	if !package_add_file(t, &c, "pkg/sub/b.odin", "package sub\nimport \"..\"\ngo :: proc() {}\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, result.has_errors)
	testing.expect_value(t, result.edges, 2)
	testing.expect_value(t, package_first_code(messages[:], result.diagnostics), "PKG004")
	testing.expect_value(t, result.diagnostics, 2)
}

@(test)
unused_and_external_imports_are_not_errors :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \"core:fmt\"\nmain :: proc() {}\n") {return}
	imports: [8]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.imports, 1)
	testing.expect_value(t, result.edges, 0)
}

@(test)
exhausted_package_buffers_fail_closed :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "package main\nimport \"core:fmt\"\nimport \"core:strings\"\nmain :: proc() {}\n") {return}
	imports: [1]Package_Import
	edges: [8]Package_Edge
	messages: [8]diagnostic.Message
	pool: [256]u8
	trail: [8]int
	scratch: [256]u8
	result := assemble_package(c.files[:c.count], imports[:], edges[:], messages[:], pool[:], trail[:], scratch[:])
	testing.expect(t, result.capacity_exceeded)
}
