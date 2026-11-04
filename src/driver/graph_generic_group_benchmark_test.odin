package driver

import "../semantic"
import "../source"
import "../syntax"
import "../target"
import "core:mem"

	@(private="package")
	graph_generic_group_benchmark :: proc(
		graph: ^Package_Graph,
		checker: semantic.Retained_Checker,
		artifact: semantic.Artifact,
		files: []semantic.Scope_ID,
		retained: []Retained_Graph_File,
		contexts: []semantic.Retained_Declaration_File,
		description: target.Description,
	) -> (i64, i64, semantic.Error) {
		for &file, index in graph.files[:graph.file_count] {
			if file.package_index != 0 || file.unit.excluded {continue}
			owner := retained[index]
			concrete, group: semantic.Collected_Declaration
			for declaration in owner.declarations[:owner.count] {
				name, name_error := semantic.symbol_name(artifact, declaration.symbol)
				if name_error != .None {return 0, 0, name_error}
				if name == "concrete" {concrete = declaration}
				if name == "group" {group = declaration}
			}
			if concrete.symbol == 0 || group.symbol == 0 {continue}
			runtime, runtime_error := semantic.artifact_scope(artifact, 0, .Package)
			if runtime_error != .None {return 0, 0, runtime_error}
			members, members_error := semantic.artifact_scope(artifact, 0, .Block)
			if members_error != .None {return 0, 0, members_error}
			context_type, context_error := semantic.artifact_struct(artifact, members)
			if context_error != .None {return 0, 0, context_error}
			_, symbol_error := semantic.artifact_symbol(artifact, "Context", runtime, .Type_Name, context_type, false, {})
			if symbol_error != .None {return 0, 0, symbol_error}
			input := semantic.Retained_Check_Input{
				checker = checker, tree = owner.tree, scope = files[index], snapshot = file.unit.snapshot,
				node = concrete.declaration, retention_owner = concrete.symbol,
				description = description, scratch = context.allocator, declaration_files = contexts,
				number_reader = {user_data = &file.unit, decode = graph_decode_number_literal},
				text_reader = {user_data = &file.unit, decode = graph_decode_text_literal},
				runtime_scope = runtime, context_availability = .Available,
			}
			report: semantic.Uncovered_Report
			signature, _, _, signature_error := semantic.retained_prepare_entity_procedure(input, concrete.symbol, &report)
			if signature_error != .None {return 0, 0, signature_error}
			if type_error := semantic.artifact_assign_symbol_type(artifact, concrete.symbol, signature); type_error != .None {
				return 0, 0, type_error
			}
			if register_error := semantic.retained_register_resolved_entity(checker, concrete.symbol, .Value); register_error != .None {
				return 0, 0, register_error
			}
			input.node, input.retention_owner = group.declaration, 0
			_, group_error := semantic.retained_resolve_declaration(input, group.symbol, &report)
			if group_error != .None {return 0, 0, group_error}
			view, view_error := source.view(file.unit.snapshot)
			if view_error != .None {return 0, 0, .Invalid_Value}
			for node, node_index in (^Parsed_Unit_Data)(file.unit.front_parsed).file_nodes {
				if node.kind != .Call_Expression {continue}
				callee, callee_error := syntax.first_child(owner.tree, syntax.Node_ID(node_index + 1))
				if callee_error != .None || callee == 0 {return 0, 0, .Invalid_Value}
				callee_node, callee_node_error := syntax.node(owner.tree, callee)
				if callee_node_error != .None {return 0, 0, .Invalid_Value}
				if callee_node.span.end > u64(len(view.text)) || callee_node.span.end < callee_node.span.start {
					return 0, 0, .Invalid_Value
				}
				if view.text[int(callee_node.span.start):int(callee_node.span.end)] != "group" {continue}
				tracker: mem.Tracking_Allocator
				mem.tracking_allocator_init(&tracker, context.allocator)
				defer mem.tracking_allocator_destroy(&tracker)
				input.scratch = mem.tracking_allocator(&tracker)
				input.node = syntax.Node_ID(node_index + 1)
				value, call_error := semantic.check_retained_expression(input, &report)
				if call_error != .None {return tracker.total_memory_allocated, tracker.peak_memory_allocated, call_error}
				if value.mode != .Value {return tracker.total_memory_allocated, tracker.peak_memory_allocated, .Invalid_Value}
				return tracker.total_memory_allocated, tracker.peak_memory_allocated, .None
			}
		}
		return 0, 0, .Unresolved
	}
