package driver

import "core:mem"
import "core:testing"

import "../source"
import "../lexer"
import "../parser"
import "../semantic"
import "../lower"
import "../ir"
import "../codegen"
import "../machine"
import "../target"

@(test)
checked_artifact_handoff_preserves_ownership_and_failure_gates :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	context.allocator = mem.tracking_allocator(&tracker)
	cases := [?]struct {text: string, transfers: bool, name, constant: string, lowerable: bool}{
		{"package main\nvalue :: 42\nmain :: proc() {}\n", true, "value", "", false},
		{"package main\nquiet :: proc \"c\"() {}\nmain :: proc() {}\n", true, "quiet", "", false},
		{"package main\nexplicit :: proc \"c\"() { return }\nmain :: proc() {}\n", true, "explicit", "", false},
		{"package main\nforeign import libc \"system:c\"\nalias :: libc\nmain :: proc() {}\n", false, "", "", false},
		{"package main\nforeign import libc \"system:c\"\nmain :: proc() { alias :: libc; _ = 1 }\n", false, "", "", false},
		{"package main\nmain :: proc() { _ = missing }\n", false, "", "", false},
		{"package main\nf :: proc(#by_ptr p: [dynamic]int) {}\nmain :: proc() {}\n", false, "", "", false},
		{"package main\nf :: proc \"c\"() -> i32 { return (1 + 2 * 3) }\nmain :: proc() {}\n", true, "f", "7", true},
		{"package main\nf :: proc \"c\"() -> i32 { return -42 }\nmain :: proc() {}\n", true, "f", "-42", true},
		{"package main\nf :: proc \"c\"() -> i32 { return 'A' }\nmain :: proc() {}\n", true, "f", "65", true},
		{"package main\nf :: proc \"c\"() -> i32 { return 'a' + 1 }\nmain :: proc() {}\n", true, "f", "98", true},
		{"package main\nf :: proc \"c\"() -> i32 { return -7 %% 3 }\nmain :: proc() {}\n", true, "f", "2", true},
		{"package main\nf :: proc \"c\"() -> i32 { return 7 %% -3 }\nmain :: proc() {}\n", true, "f", "-2", true},
		{"package main\nf :: proc \"c\"() -> i32 { return -7 %% -3 }\nmain :: proc() {}\n", true, "f", "-1", true},
		{"package main\nf :: proc \"c\"() -> i32 { return -1 >> 4 }\nmain :: proc() {}\n", true, "f", "-1", true},
		{"package main\nT :: i32\nf :: proc \"c\"() -> T { return 7 }\nmain :: proc() {}\n", true, "f", "7", true},
		{"package main\nf :: proc() -> i32 { return 7 }\nmain :: proc() {}\n", true, "f", "7", false},
		{"package main\nf :: proc \"c\"(x: i32) -> i32 { return 7 }\nmain :: proc() {}\n", true, "f", "7", false},
		{"package main\nf :: proc \"c\"() -> u8 { return 7 }\nmain :: proc() {}\n", true, "f", "7", false},
		{"package main\nf :: proc \"c\"() -> f32 { return 7 }\nmain :: proc() {}\n", true, "f", "", false},
		{"package main\ng :: proc() -> i32 { return 7 }\nf :: proc \"c\"() -> i32 { return g() }\nmain :: proc() {}\n", true, "f", "", false},
		{"package main\nf :: proc \"c\"() -> i32 { x := 1; _ = x; return 7 }\nmain :: proc() {}\n", true, "f", "", false},
		{"package main\nC :: 7\nf :: proc \"c\"() -> i32 { return C }\nmain :: proc() {}\n", true, "f", "", false},
		{"package main\nf :: proc \"c\"() -> i32 { return \"bad\" }\nmain :: proc() {}\n", false, "", "", false},
	}
	for item in cases {
		old, current: check_case
		snapshot, source_error := source.create_snapshot(1, "input", item.text, context.allocator)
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
		baseline := check_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, old.nodes[:], old.digits[:], old.strings[:], old.messages[:], old.labels[:], old.notes[:], old.pool[:], parsed)
		artifact: semantic.Artifact
		result := check_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, current.nodes[:], current.digits[:], current.strings[:], current.messages[:], current.labels[:], current.notes[:], current.pool[:], parsed, &artifact)
		testing.expect_value(t, result.error, baseline.error)
		testing.expect_value(t, result.checked, baseline.checked)
		testing.expect_value(t, result.skipped, baseline.skipped)
		testing.expect_value(t, result.diagnostics, baseline.diagnostics)
		for i in 0..<result.diagnostics {
			testing.expect_value(t, current.messages[i].code, old.messages[i].code)
			testing.expect_value(t, current.messages[i].message, old.messages[i].message)
			testing.expect_value(t, current.messages[i].primary, old.messages[i].primary)
			testing.expect_value(t, current.messages[i].severity, old.messages[i].severity)
			testing.expect_value(t, current.messages[i].help, old.messages[i].help)
			testing.expect_value(t, len(current.messages[i].labels), len(old.messages[i].labels))
			if len(current.messages[i].labels) == len(old.messages[i].labels) {
				for j in 0..<len(current.messages[i].labels) {testing.expect_value(t, current.messages[i].labels[j], old.messages[i].labels[j])}
			}
			testing.expect_value(t, len(current.messages[i].notes), len(old.messages[i].notes))
			if len(current.messages[i].notes) == len(old.messages[i].notes) {
				for j in 0..<len(current.messages[i].notes) {testing.expect_value(t, current.messages[i].notes[j], old.messages[i].notes[j])}
			}
		}
		testing.expect(t, (artifact != nil) == item.transfers)
		testing.expect(t, (result.package_scope != 0) == item.transfers)
		if item.transfers {
			_, bad := semantic.artifact_scope(artifact, 0, .Package)
			testing.expect_value(t, bad, semantic.Error.Published)
			prior := artifact
			blocked := check_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, current.nodes[:], current.digits[:], current.strings[:], current.messages[:], current.labels[:], current.notes[:], current.pool[:], parsed, &artifact)
			testing.expect_value(t, blocked.error, Check_Error.Bad_Input)
			testing.expect(t, artifact == prior)
		}
		no_parse: semantic.Artifact
		bad_input := check_unit(snapshot, tokens, raw, current.outline[:outlined.node_count], outlined, workspace, default_check_description(), context.allocator, current.nodes[:], current.digits[:], current.strings[:], current.messages[:], current.labels[:], current.notes[:], current.pool[:], nil, &no_parse)
		testing.expect_value(t, bad_input.error, Check_Error.Bad_Input)
		testing.expect(t, no_parse == nil)
		destroy_parsed_unit(&parsed)
		parser.destroy_expression_workspace(&workspace)
		source.destroy_snapshot(&snapshot)
		if artifact != nil {
			main_symbol, main_error := semantic.lookup_name(artifact, result.package_scope, "main")
			testing.expect_value(t, main_error, semantic.Error.None)
			empty_main, empty_error := semantic.empty_procedure_info(artifact, main_symbol)
			testing.expect_value(t, empty_error, semantic.Error.None)
			testing.expect_value(t, empty_main.procedure, main_symbol)
			symbol, lookup_error := semantic.lookup_name(artifact, result.package_scope, item.name)
			testing.expect_value(t, lookup_error, semantic.Error.None)
			empty_value, value_error := semantic.empty_procedure_info(artifact, symbol)
			if item.name == "quiet" {
				testing.expect_value(t, value_error, semantic.Error.None)
				testing.expect_value(t, empty_value.procedure, symbol)
			} else {
				testing.expect_value(t, value_error, semantic.Error.Unresolved)
			}
			name, name_error := semantic.symbol_name(artifact, symbol)
			testing.expect_value(t, name_error, semantic.Error.None)
			testing.expect_value(t, name, item.name)
			returned, return_error := semantic.constant_return_info(artifact, symbol)
			description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
			if item.constant == "" {
				testing.expect_value(t, return_error, semantic.Error.Unresolved)
				module, _, lower_error := lower.constant_i32_return(context.allocator, artifact, symbol, item.name, .Export, description)
				testing.expect_value(t, lower_error, lower.Error.Unsupported)
				testing.expect(t, module == nil)
			} else {
				testing.expect_value(t, return_error, semantic.Error.None)
				text, text_error := semantic.constant_text(artifact, returned.constant)
				testing.expect_value(t, text_error, semantic.Error.None)
				testing.expect_value(t, text, item.constant)
				module, _, lower_error := lower.constant_i32_return(context.allocator, artifact, symbol, item.name, .Export, description)
				semantic.destroy_artifact(&artifact)
				if !item.lowerable {
					testing.expect_value(t, lower_error, lower.Error.Unsupported)
					testing.expect(t, module == nil)
				} else if testing.expect_value(t, lower_error, lower.Error.None) {
					info, info_error := ir.i32_return_info(module)
					testing.expect_value(t, info_error, ir.Error.None)
					expected: i32 = 7
					if item.constant == "-42" {expected = -42}
					if item.constant == "65" {expected = 65}
					if item.constant == "98" {expected = 98}
					if item.constant == "2" {expected = 2}
					if item.constant == "-2" {expected = -2}
					if item.constant == "-1" {expected = -1}
					testing.expect_value(t, info.constant, expected)
					text_artifact, _, emit_error := codegen.emit_i32_return(context.allocator, description, module)
					ir.destroy_module(&module)
					if testing.expect_value(t, emit_error, codegen.Error.None) {
						text_info, text_info_error := machine.text_info(text_artifact)
						testing.expect_value(t, text_info_error, machine.Error.None)
						testing.expect_value(t, text_info.root, machine.Root_Reason.Export)
						bytes: [6]u8
						testing.expect_value(t, machine.copy_text(text_artifact, text_info.section, bytes[:]), machine.Error.None)
						bits := u32(expected)
						testing.expect_value(t, bytes, [6]u8{0xb8, u8(bits & 0xff), u8((bits >> 8) & 0xff), u8((bits >> 16) & 0xff), u8(bits >> 24), 0xc3})
						machine.destroy_artifact(&text_artifact)
					}
				}
				ir.destroy_module(&module)
			}
			semantic.destroy_artifact(&artifact)
		}
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}
