package driver

import "../diagnostic"
import "core:testing"

@(test)
filename_target_selection_uses_the_final_target_words :: proc(t: ^testing.T) {
	Example :: struct {name: string, selected: bool}
	examples := [?]Example{
		{"main.odin", true}, {"bad_test.odin", true}, {".bad.odin", false},
		{".odin", true}, {"bad_linux.odin", false}, {"bad_windows.odin", true},
		{"bad_amd64.odin", true}, {"bad_arm64.odin", false},
		{"bad_windows_amd64.odin", true}, {"bad_linux_amd64.odin", false},
		{"bad_arm64_windows.odin", false}, {"bad_linux_windows.odin", true},
		{"bad_windows_linux.odin", false}, {"bad_linux_test.odin", true},
		{"bad_windows_other.odin", true}, {"bad.orca.odin", true},
		{"bad_orca.odin", false}, {"bad.other", false},
	}
	for example in examples {
		testing.expect(t, select_source_filename(example.name, ".odin", Build_Config{"windows", "amd64"}) == example.selected, example.name)
	}
}

@(test)
build_tags_select_by_configured_os_and_arch :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/win.odin", "#+build windows\npackage main\npicked :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/nix.odin", "#+build linux\npackage main\npicked :: 2\n") {return}
	selections: [2]File_Selection
	messages: [8]diagnostic.Message
	windows := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !windows.has_errors)
	testing.expect(t, selections[0].selected)
	testing.expect(t, !selections[1].selected)
	testing.expect_value(t, windows.selected, 1)
	testing.expect_value(t, windows.excluded, 1)
	flipped: [2]File_Selection
	linux := select_package_files(c.files[:c.count], Build_Config{"linux", "arm64"}, flipped[:], messages[:])
	testing.expect(t, !linux.has_errors)
	testing.expect(t, !flipped[0].selected)
	testing.expect(t, flipped[1].selected)
	testing.expect_value(t, flipped[1].failed_line, -1)
}

@(test)
build_tag_lines_combine_with_or_and_and :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build windows, linux\npackage main\na :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+build windows\n#+build linux\npackage main\nb :: 1\n") {return}
	selections: [2]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, selections[0].selected)
	testing.expect(t, !selections[1].selected)
	testing.expect_value(t, selections[1].build_lines, 2)
	testing.expect_value(t, selections[1].failed_line, 1)
}

@(test)
build_tag_vocabulary_includes_reference_targets :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build !bedrock\npackage main\na :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+build wasm32, wasm64p32\npackage main\nb :: 1\n") {return}
	selections: [2]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, selections[0].selected && !selections[1].selected)
}

@(test)
build_tag_bedrock_uses_explicit_mode :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build bedrock\npackage main\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+build !bedrock\npackage main\n") {return}
	selections: [2]File_Selection
	messages: [8]diagnostic.Message
	for enabled in ([?]bool{false, true}) {
		result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:], bedrock = enabled)
		testing.expect(t, !result.has_errors && selections[0].selected == enabled && selections[1].selected != enabled)
	}
}

@(test)
build_tag_alternatives_combine_operating_system_and_architecture :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build windows amd64\npackage main\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+build js wasm32, js wasm64p32\npackage main\n") {return}
	if !package_add_file(t, &c, "pkg/c.odin", "#+build linux amd64, !linux amd64\npackage main\n") {return}
	selections: [3]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, selections[0].selected && !selections[1].selected && selections[2].selected)
}

@(test)
build_tag_empty_alternatives :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build linux,,\npackage main\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+build linux,\npackage main\n") {return}
	selections: [2]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, selections[0].selected && !selections[1].selected)
}

@(test)
build_tag_negation_emptiness_and_ignore :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build !linux\n#+build\n#+build windows,,amd64,\npackage main\na :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+build windows\n#+build ignore\npackage main\nb :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/c.odin", "#+build windows\n#+build !ignore\npackage main\nc :: 1\n") {return}
	selections: [3]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, selections[0].selected)
	testing.expect_value(t, selections[0].build_lines, 3)
	testing.expect(t, !selections[1].selected)
	testing.expect_value(t, selections[1].build_lines, 2)
	testing.expect_value(t, selections[1].failed_line, 1)
	testing.expect(t, !selections[2].selected)
	testing.expect_value(t, selections[2].build_lines, 2)
	testing.expect_value(t, selections[2].failed_line, 1)
}

@(test)
unknown_build_words_and_malformed_lines_fail :: proc(t: ^testing.T) {
	Example :: struct {text, code: string}
	examples := [?]Example{
		{"#+build frobnicate\npackage main\na :: 1\n", "PKG006"},
		{"#+build windows linux\npackage main\na :: 1\n", "PKG007"},
		{"#+build ! windows\npackage main\na :: 1\n", "PKG007"},
	}
	for example in examples {
		c: Package_Case
		if !package_add_file(t, &c, "pkg/a.odin", example.text) {
			package_destroy_case(&c)
			continue
		}
		selections: [1]File_Selection
		messages: [8]diagnostic.Message
		text_pool: [1024]u8
		result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:], text_pool[:])
		testing.expect(t, result.has_errors, example.text)
		testing.expect(t, selections[0].selected, example.text)
		testing.expect_value(t, package_first_code(messages[:], result.diagnostics), example.code)
		package_destroy_case(&c)
	}
}

@(test)
ignore_tags_exclude_files :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+ignore\npackage main\na :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "#+ignore_extra\npackage main\nb :: 1\n") {return}
	selections: [2]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect_value(t, result.excluded, 2)
	testing.expect(t, !selections[0].selected && !selections[1].selected)
}

@(test)
non_build_tags_never_select :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+vet !tabs\n#+feature foo\n#+build windows\npackage main\na :: 1\n") {return}
	selections: [1]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"linux", "arm64"}, selections[:], messages[:])
	testing.expect(t, !result.has_errors)
	testing.expect(t, !selections[0].selected)
	testing.expect_value(t, selections[0].build_lines, 1)
}

@(test)
exhausted_selection_buffers_fail_closed :: proc(t: ^testing.T) {
	c: Package_Case
	defer package_destroy_case(&c)
	if !package_add_file(t, &c, "pkg/a.odin", "#+build windows\npackage main\na :: 1\n") {return}
	if !package_add_file(t, &c, "pkg/b.odin", "package main\nb :: 1\n") {return}
	selections: [1]File_Selection
	messages: [8]diagnostic.Message
	result := select_package_files(c.files[:c.count], Build_Config{"windows", "amd64"}, selections[:], messages[:])
	testing.expect(t, result.capacity_exceeded)
}
