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
checked_call_handoff_preserves_dependency_and_failure_gates :: proc(t: ^testing.T) {
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	context.allocator = mem.tracking_allocator(&tracker)
	cases := [?]struct {text: string, transfer, recorded, lowerable, is_void: bool}{
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\nf :: proc \"c\"() -> i32 { return g() }\nmain :: proc() {}\n", true, true, true, false},
		{"package main\nf :: proc \"c\"() -> i32 { return (g()) }\ng :: proc \"c\"() -> i32 { return 7 }\nmain :: proc() {}\n", true, true, true, false},
		{"package main\ng :: proc() -> i32 { return 7 }\nf :: proc \"c\"() -> i32 { return g() }\nmain :: proc() {}\n", true, true, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\nf :: proc() -> i32 { return g() }\nmain :: proc() {}\n", true, true, false, false},
		{"package main\ng :: proc \"c\"() -> u8 { return 7 }\nf :: proc \"c\"() -> u8 { return g() }\nmain :: proc() {}\n", true, true, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\nf :: proc \"c\"(x: i32) -> i32 { return g() }\nmain :: proc() {}\n", true, true, false, false},
		{"package main\ng :: proc \"c\"(x: i32 = 7) -> i32 { return x }\nf :: proc \"c\"() -> i32 { return g() }\nmain :: proc() {}\n", true, false, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\np :: g\nf :: proc \"c\"() -> i32 { return p() }\nmain :: proc() {}\n", true, false, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\np: proc \"c\"() -> i32 = g\nf :: proc \"c\"() -> i32 { return p() }\nmain :: proc() {}\n", true, false, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\nf :: proc \"c\"() -> i32 { x := 1; _ = x; return g() }\nmain :: proc() {}\n", true, false, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\nh :: proc \"c\"() -> i32 { return 8 }\nf :: proc \"c\"() -> i32 { if true { return g() } else { return h() } }\nmain :: proc() {}\n", true, false, false, false},
		{"package main\ng :: proc \"c\"() -> i32 { return 7 }\nf :: proc \"c\"(x: Missing) -> i32 { return g() }\nmain :: proc() {}\n", false, false, false, false},
		{"package main\nf :: proc \"c\"() -> i32 { return missing() }\nmain :: proc() {}\n", false, false, false, false},
		{"package main\ng :: proc \"c\"() {}\nf :: proc \"c\"() { g() }\nmain :: proc() {}\n", true, true, true, true},
		{"package main\nf :: proc \"c\"() { (g()) }\ng :: proc \"c\"() {}\nmain :: proc() {}\n", true, true, true, true},
		{"package main\ng :: proc \"contextless\"() {}\nf :: proc \"c\"() { g() }\nmain :: proc() {}\n", true, true, false, true},
		{"package main\ng :: proc \"c\"() {}\nf :: proc() { g() }\nmain :: proc() {}\n", true, true, false, true},
		{"package main\ng :: proc \"c\"() {}\nf :: proc \"c\"(x: i32) { g() }\nmain :: proc() {}\n", true, true, false, true},
		{"package main\ng :: proc \"c\"(x: i32 = 7) {}\nf :: proc \"c\"() { g() }\nmain :: proc() {}\n", true, false, false, true},
		{"package main\ng :: proc \"c\"() {}\np :: g\nf :: proc \"c\"() { p() }\nmain :: proc() {}\n", true, false, false, true},
		{"package main\ng :: proc \"c\"() {}\np: proc \"c\"() = g\nf :: proc \"c\"() { p() }\nmain :: proc() {}\n", true, false, false, true},
		{"package main\ng :: proc \"c\"() {}\nf :: proc \"c\"() { g(); g() }\nmain :: proc() {}\n", true, false, false, true},
		{"package main\ng :: proc \"c\"() {}\nf :: proc \"c\"() { defer g() }\nmain :: proc() {}\n", true, false, false, true},
		{"package main\ng :: proc \"c\"() {}\nf :: proc \"c\"() { if true { g() } }\nmain :: proc() {}\n", true, false, false, true},
		{"package main\nf :: proc \"c\"() { missing() }\nmain :: proc() {}\n", false, false, false, true},
	}
	for item in cases {
		old, current: check_case
		snapshot, source_error := source.create_snapshot(1, "input", item.text, context.allocator)
		if !testing.expect_value(t, source_error, source.Error.None) {continue}
		lexical, lex_error := lexer.scan(snapshot, current.raw[:], current.probe[:])
		if !testing.expect_value(t, lex_error, lexer.Error.None) {source.destroy_snapshot(&snapshot); continue}
		normalized, normalize_error := parser.normalize_input(snapshot, current.raw[:lexical.token_count], current.input[:], current.probe[:])
		if !testing.expect_value(t, normalize_error, parser.Input_Error.None) {source.destroy_snapshot(&snapshot); continue}
		tokens, raw := current.input[:normalized.token_count], current.raw[:lexical.token_count]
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
		testing.expect(t, (artifact != nil) == item.transfer)
		destroy_parsed_unit(&parsed)
		parser.destroy_expression_workspace(&workspace)
		source.destroy_snapshot(&snapshot)
		if artifact != nil {
			caller, caller_error := semantic.lookup_name(artifact, result.package_scope, "f")
			testing.expect_value(t, caller_error, semantic.Error.None)
			call, call_error := semantic.call_return_info(artifact, caller)
			if item.recorded {
				if testing.expect_value(t, call_error, semantic.Error.None) {
					callee, callee_error := semantic.lookup_name(artifact, result.package_scope, "g")
					testing.expect_value(t, callee_error, semantic.Error.None)
					testing.expect_value(t, call.callee, callee)
					if item.is_void {testing.expect_value(t, call.result_type, semantic.Type_ID(0))}
					description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
					module: ir.Module
					lower_error: lower.Error
					if item.is_void {
						module, _, lower_error = lower.direct_void_call(context.allocator, artifact, caller, callee, "f", "g", .Export, description)
					} else {
						module, _, lower_error = lower.direct_i32_call(context.allocator, artifact, caller, callee, "f", "g", .Export, description)
					}
					if item.lowerable && testing.expect_value(t, lower_error, lower.Error.None) {
						text: machine.Artifact
						emit_error: codegen.Error
						if item.is_void {
							info, info_error := ir.void_call_info(module)
							testing.expect_value(t, info_error, ir.Error.None)
							testing.expect_value(t, info.location, call.span)
							text, _, emit_error = codegen.emit_void_call(context.allocator, description, module)
						} else {
							info, info_error := ir.i32_call_info(module)
							testing.expect_value(t, info_error, ir.Error.None)
							testing.expect_value(t, info.location, call.span)
							text, _, emit_error = codegen.emit_i32_call(context.allocator, description, module)
						}
						if testing.expect_value(t, emit_error, codegen.Error.None) {
							fixup, fixup_error := machine.fixup_info(text, 0)
							testing.expect_value(t, fixup_error, machine.Error.None)
							testing.expect_value(t, fixup.symbol, machine.Symbol_ID(2))
							machine.destroy_artifact(&text)
						}
					} else if !item.lowerable {testing.expect_value(t, lower_error, lower.Error.Unsupported)}
					ir.destroy_module(&module)
				}
			} else {testing.expect_value(t, call_error, semantic.Error.Unresolved)}
			semantic.destroy_artifact(&artifact)
		}
		testing.expect_value(t, len(tracker.allocation_map), 0)
	}
}
