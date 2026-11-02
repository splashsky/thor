package main

import "core:os"
import "core:fmt"

import "seam:source"
import "seam:lexer"
import "seam:parser"
import "seam:syntax"
import "seam:diagnostic"
import "seam:driver"
import "seam:semantic"
import "seam:ir"
import "seam:lower"
import "seam:codegen"
import "seam:machine"
import "seam:object"
import "seam:target"

main :: proc() {os.exit(run())}

run :: proc() -> int {
	graph := len(os.args) >= 6 && os.args[4] == "--graph"
	void_return := len(os.args) == 5 && os.args[4] == "--void"
	if len(os.args) != 4 && len(os.args) != 6 && !graph && !void_return {return 2}
	input, read_error := os.read_entire_file(os.args[1], context.allocator)
	if read_error != nil {return 4}
	defer delete(input, context.allocator)
	if len(input) > 1 << 20 {return 4}
	snapshot, source_error := source.create_snapshot(1, os.args[1], string(input), context.allocator)
	if source_error != .None {return 4}
	defer source.destroy_snapshot(&snapshot)
	capacity := len(input) + 1
	raw := make([]lexer.Token, capacity, context.allocator)
	tokens := make([]parser.Input_Token, capacity, context.allocator)
	token_scratch := make([]syntax.Token_Index, capacity, context.allocator)
	outline_nodes := make([]syntax.Node, capacity * 4 + 64, context.allocator)
	nodes := make([]syntax.Node, capacity * 4 + 64, context.allocator)
	messages := make([]diagnostic.Message, 2048, context.allocator)
	labels := make([]diagnostic.Label, 2048, context.allocator)
	notes := make([]string, 2048, context.allocator)
	bytes := make([]u8, max(8192, capacity * 64), context.allocator)
	digits := make([]u8, max(8192, capacity * 4), context.allocator)
	strings := make([]u8, max(8192, capacity * 4), context.allocator)
	outcomes := make([]driver.Unit_Outcome, capacity * 4 + 64, context.allocator)
	stack := make([]driver.Unit_Pending, capacity * 4 + 64, context.allocator)
	defer delete(raw, context.allocator)
	defer delete(tokens, context.allocator)
	defer delete(token_scratch, context.allocator)
	defer delete(outline_nodes, context.allocator)
	defer delete(nodes, context.allocator)
	defer delete(messages, context.allocator)
	defer delete(labels, context.allocator)
	defer delete(notes, context.allocator)
	defer delete(bytes, context.allocator)
	defer delete(digits, context.allocator)
	defer delete(strings, context.allocator)
	defer delete(outcomes, context.allocator)
	defer delete(stack, context.allocator)
	if raw == nil || tokens == nil || token_scratch == nil || outline_nodes == nil || nodes == nil || messages == nil || labels == nil || notes == nil || bytes == nil || digits == nil || strings == nil || outcomes == nil || stack == nil {return 4}
	lexical, lex_error := lexer.scan(snapshot, raw, messages)
	if lex_error != .None || lexical.has_errors {return 4}
	normalized, normalize_error := parser.normalize_input(snapshot, raw[:lexical.token_count], tokens, messages)
	if normalize_error != .None || normalized.has_errors {return 4}
	input_tokens := tokens[:normalized.token_count]
	input_raw := raw[:lexical.token_count]
	workspace, workspace_error := parser.create_expression_workspace(len(input_tokens), context.allocator)
	if workspace_error != .None {return 4}
	defer parser.destroy_expression_workspace(&workspace)
	outlined, outline_error := parser.outline(snapshot, input_tokens, token_scratch, false, outline_nodes, messages)
	if outline_error != .None || outlined.has_errors {return 4}
	parsed, parsed_ok := driver.create_parsed_unit(context.allocator)
	if !parsed_ok {return 4}
	defer driver.destroy_parsed_unit(&parsed)
	discharged := driver.discharge_unit(snapshot, input_tokens, input_raw, outline_nodes[:outlined.node_count], outlined, false, workspace, nodes, messages, outcomes, stack, digits, strings, parsed)
	if !discharged.api_ok || !discharged.complete || discharged.has_errors {return 4}
	description := target.Description{architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
	artifact: semantic.Artifact
	checked := driver.check_unit(snapshot, input_tokens, input_raw, outline_nodes[:outlined.node_count], outlined, workspace, description, context.allocator, nodes, digits, strings, messages, labels, notes, bytes, parsed, &artifact)
	defer semantic.destroy_artifact(&artifact)
	if checked.error != .None || checked.skipped != 0 || checked.diagnostics != 0 || artifact == nil {
		if graph && checked.error == .None {
			for message in messages[:checked.diagnostics] {
				os.write_string(os.stderr, message.message)
				os.write_string(os.stderr, "\n")
			}
		}
		return 4
	}
	binding_start := 5
	if graph && len(os.args) > 5 && os.args[5] == "--fork" {
		fork, fork_error := semantic.fork_artifact(artifact, context.allocator)
		if fork_error != .None {return 4}
		semantic.destroy_artifact(&artifact)
		artifact = fork
		if semantic.publish_artifact(artifact) != .None {return 4}
		binding_start = 6
	}
	procedure, lookup_error := semantic.lookup_name(artifact, checked.package_scope, os.args[2])
	if lookup_error != .None || procedure == 0 {return 3}
	if graph {
		if binding_start >= len(os.args) {return 2}
		bindings := make([]driver.Fragment_Binding, len(os.args) - binding_start, context.allocator)
		outputs := make([]driver.Fragment_Object, len(bindings), context.allocator)
		roots := make([]driver.Fragment_Root, len(bindings) + 1, context.allocator)
		if bindings == nil || outputs == nil || roots == nil {delete(bindings, context.allocator); delete(outputs, context.allocator); delete(roots, context.allocator); return 4}
		defer delete(bindings, context.allocator)
		defer delete(roots, context.allocator)
		defer {
			for &item in outputs {object.destroy_artifact(&item.artifact)}
			delete(outputs, context.allocator)
		}
		roots[0] = {procedure, .Export}
		root_count := 1
		for written, i in os.args[binding_start:] {
			name := written
			external := false
			prefix := "--external:"
			if len(name) > len(prefix) && name[:len(prefix)] == prefix {name = name[len(prefix):]; external = true}
			root_prefix := "--root:"
			is_root := len(name) > len(root_prefix) && name[:len(root_prefix)] == root_prefix
			if is_root {name = name[len(root_prefix):]}
			dual_prefix := "--entry-export:"
			dual := len(name) > len(dual_prefix) && name[:len(dual_prefix)] == dual_prefix
			if dual {name = name[len(dual_prefix):]}
			entry_prefix := "--entry:"
			entry := len(name) > len(entry_prefix) && name[:len(entry_prefix)] == entry_prefix
			if entry {name = name[len(entry_prefix):]}
			symbol, symbol_error := semantic.lookup_name(artifact, checked.package_scope, name)
			if symbol_error != .None || symbol == 0 {return 3}
			bindings[i] = {symbol, name, external}
			if is_root {roots[root_count] = {symbol, .Export}; root_count += 1}
			if entry {
				if symbol != procedure {return 4}
				roots[0].reason = .Entry
			}
			if dual {
				if symbol != procedure {return 4}
				roots[0].reason = .Entry
				roots[root_count] = {symbol, .Export}
				root_count += 1
			}
		}
		count, graph_error := driver.emit_reachable_fragments(context.allocator, artifact, roots[:root_count], bindings, description, outputs)
		if graph_error == .Unsupported {return 3}
		if graph_error != .None {return 4}
		for item in outputs[:count] {
			root_info, root_error := object.root_info(item.artifact)
			if root_error != .None {return 4}
			expected_reason := machine.Root_Reason.Dependency
			for root in roots[:root_count] {
				if root.symbol != item.symbol {continue}
				if expected_reason != .Dependency {expected_reason = .Entry_Export} else if root.reason == .Entry {expected_reason = .Entry} else {expected_reason = .Export}
			}
			if root_info.reason != expected_reason {return 4}
			name := ""
			for binding in bindings {if binding.symbol == item.symbol {name = binding.link_name; break}}
			if name == "" {return 4}
			info, info_error := object.artifact_info(item.artifact)
			if info_error != .None {return 4}
			output := make([]u8, int(info.bytes), context.allocator)
			if output == nil {return 4}
			copy_error := object.copy_bytes(item.artifact, output)
			if copy_error != .None {delete(output, context.allocator); return 4}
			write_error := os.write_entire_file(fmt.tprintf("%s/%s.obj", os.args[3], name), output)
			delete(output, context.allocator)
			if write_error != nil {return 4}
		}
		return 0
	}
	module: ir.Module
	lower_error: lower.Error
	if void_return {
		module, _, lower_error = lower.empty_void_return(context.allocator, artifact, procedure, os.args[2], .Export, description)
	} else if len(os.args) == 6 {
		callee, callee_error := semantic.lookup_name(artifact, checked.package_scope, os.args[4])
		if callee_error != .None || callee == 0 {return 3}
		module, _, lower_error = lower.direct_i32_call(context.allocator, artifact, procedure, callee, os.args[2], os.args[5], .Export, description)
	} else {
		module, _, lower_error = lower.constant_i32_return(context.allocator, artifact, procedure, os.args[2], .Export, description)
	}
	if lower_error == .Unsupported {return 3}
	if lower_error != .None {return 4}
	defer ir.destroy_module(&module)
	text: machine.Artifact
	emit_error: codegen.Error
	if void_return {
		text, _, emit_error = codegen.emit_void_return(context.allocator, description, module)
	} else if len(os.args) == 6 {
		text, _, emit_error = codegen.emit_i32_call(context.allocator, description, module)
	} else {
		text, _, emit_error = codegen.emit_i32_return(context.allocator, description, module)
	}
	if emit_error != .None {return 4}
	defer machine.destroy_artifact(&text)
	obj, object_error := object.create_coff(context.allocator, description, text)
	if object_error != .None {return 4}
	defer object.destroy_artifact(&obj)
	info, info_error := object.artifact_info(obj)
	if info_error != .None {return 4}
	output := make([]u8, int(info.bytes), context.allocator)
	defer delete(output, context.allocator)
	if output == nil || object.copy_bytes(obj, output) != .None {return 4}
	if os.write_entire_file(os.args[3], output) != nil {return 4}
	return 0
}
