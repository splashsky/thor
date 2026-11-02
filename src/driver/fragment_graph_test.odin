package driver

import "core:mem"
import "core:testing"

import "../semantic"
import "../ir"
import "../machine"
import "../object"
import "../target"

@(private="package")
Fragment_Failure_Allocator :: struct {
	backing: mem.Allocator,
	remaining: int,
}

@(private="package")
fragment_failure_allocator :: proc(data: rawptr, mode: mem.Allocator_Mode, size, alignment: int, old_memory: rawptr, old_size: int, loc := #caller_location) -> ([]byte, mem.Allocator_Error) {
	state := (^Fragment_Failure_Allocator)(data)
	if mode == .Alloc || mode == .Alloc_Non_Zeroed {
		if state.remaining == 0 {return nil, .Out_Of_Memory}
		state.remaining -= 1
	}
	return state.backing.procedure(state.backing.data, mode, size, alignment, old_memory, old_size, loc)
}

@(private="package")
fragment_test_target :: proc() -> target.Description {
	return {architecture = "amd64", operating_system = "windows", abi = "msvc", object_format = "coff", pointer_bits = 64, byte_order = .Little}
}

@(private="package")
fragment_test_artifact :: proc(cycle: bool, missing: bool = false) -> (semantic.Artifact, [4]semantic.Symbol_ID, bool) {
	artifact, error := semantic.create_artifact(context.allocator)
	if error != .None {return nil, {}, false}
	root, _ := semantic.artifact_scope(artifact, 0, .Package)
	params, _ := semantic.artifact_scope(artifact, root, .Block)
	results, _ := semantic.artifact_scope(artifact, root, .Block)
	integer, _ := semantic.artifact_integer(artifact, true, 32)
	_, _ = semantic.artifact_symbol(artifact, "result", results, .Variable, integer, false, {})
	type, _ := semantic.artifact_proc(artifact, params, results, "c")
	ids: [4]semantic.Symbol_ID
	for name, i in ([4]string{"f", "g", "h", "dead"}) {ids[i], _ = semantic.artifact_symbol(artifact, name, root, .Procedure, type, false, {})}
	constant, _ := semantic.artifact_constant_integer(artifact, 0, "42")
	good := semantic.artifact_record_call_return(artifact, {ids[0], ids[1], integer, {1, 0, 1}}) == .None
	if cycle {
		good = good && semantic.artifact_record_call_return(artifact, {ids[1], ids[0], integer, {1, 2, 3}}) == .None
	} else {
		good = good && semantic.artifact_record_call_return(artifact, {ids[1], ids[2], integer, {1, 2, 3}}) == .None
		if !missing {good = good && semantic.artifact_record_constant_return(artifact, {ids[2], integer, constant, {1, 4, 5}}) == .None}
	}
	good = good && semantic.artifact_record_constant_return(artifact, {ids[3], integer, constant, {1, 6, 7}}) == .None
	good = good && semantic.publish_artifact(artifact) == .None
	if !good {semantic.destroy_artifact(&artifact); return nil, {}, false}
	return artifact, ids, true
}

@(test)
fragment_graph_emits_reachable_dependencies_once :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	out: [4]Fragment_Object
	roots := [1]Fragment_Root{{ids[0], .Export}}
	count, error := emit_reachable_fragments(mem.tracking_allocator(&tracker), artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	if !testing.expect_value(t, error, Fragment_Error.None) {return}
	testing.expect_value(t, count, 3)
	for i in 0..<count {
		testing.expect_value(t, out[i].symbol, ids[i])
		testing.expect_value(t, out[i].retained_by, ids[i - 1] if i > 0 else semantic.Symbol_ID(0))
		root, root_error := object.root_info(out[i].artifact)
		testing.expect_value(t, root_error, object.Error.None)
		testing.expect_value(t, root.reason, machine.Root_Reason.Export if i == 0 else machine.Root_Reason.Dependency)
		name: [8]u8
		testing.expect_value(t, object.copy_root_name(out[i].artifact, name[:]), object.Error.None)
		testing.expect_value(t, string(name[:root.name_bytes]), bindings[i].link_name)
		object.destroy_artifact(&out[i].artifact)
	}
	testing.expect(t, out[3].artifact == nil)
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
fragment_graph_after_artifact_fork_keeps_edges_and_liveness :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	fork, fork_error := semantic.fork_artifact(artifact, context.allocator)
	semantic.destroy_artifact(&artifact)
	if !testing.expect_value(t, fork_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&fork)
	if !testing.expect_value(t, semantic.publish_artifact(fork), semantic.Error.None) {return}
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}}
	roots := [1]Fragment_Root{{ids[0], .Export}}
	out: [4]Fragment_Object
	count, error := emit_reachable_fragments(context.allocator, fork, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.None)
	testing.expect_value(t, count, 3)
	if count == 3 {
		for i in 0..<count {
			testing.expect_value(t, out[i].symbol, ids[i])
			testing.expect_value(t, out[i].retained_by, ids[i - 1] if i > 0 else semantic.Symbol_ID(0))
		}
	}
	for &item in out {object.destroy_artifact(&item.artifact); item = {}}
}

@(test)
fragment_graph_keeps_mixed_roots_and_drops_unreachable_void :: proc(t: ^testing.T) {
	original, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	artifact, fork_error := semantic.fork_artifact(original, context.allocator)
	semantic.destroy_artifact(&original)
	if !testing.expect_value(t, fork_error, semantic.Error.None) {return}
	defer semantic.destroy_artifact(&artifact)
	root, scope_error := semantic.symbol_scope(artifact, ids[0])
	if !testing.expect_value(t, scope_error, semantic.Error.None) {return}
	params, _ := semantic.artifact_scope(artifact, root, .Block)
	results, _ := semantic.artifact_scope(artifact, root, .Block)
	proc_type, _ := semantic.artifact_proc(artifact, params, results, "c")
	quiet, _ := semantic.artifact_symbol(artifact, "quiet", root, .Procedure, proc_type, false, {})
	dead, _ := semantic.artifact_symbol(artifact, "dead_void", root, .Procedure, proc_type, false, {})
	testing.expect_value(t, semantic.artifact_record_empty_procedure(artifact, {quiet, {1, 8, 10}}), semantic.Error.None)
	testing.expect_value(t, semantic.artifact_record_empty_procedure(artifact, {dead, {1, 11, 13}}), semantic.Error.None)
	if !testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None) {return}
	bindings := [6]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}, {quiet, "quiet", false}, {dead, "dead_void", false}}
	roots := [3]Fragment_Root{{ids[0], .Entry}, {quiet, .Entry}, {quiet, .Export}}
	out: [6]Fragment_Object
	count, error := emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.None)
	testing.expect_value(t, count, 4)
	if count == 4 {
		for i in 0..<3 {
			testing.expect_value(t, out[i].symbol, ids[i])
			testing.expect_value(t, out[i].retained_by, ids[i - 1] if i > 0 else semantic.Symbol_ID(0))
		}
		testing.expect_value(t, out[3].symbol, quiet)
		testing.expect_value(t, out[3].retained_by, semantic.Symbol_ID(0))
		info, info_error := object.root_info(out[3].artifact)
		testing.expect_value(t, info_error, object.Error.None)
		testing.expect_value(t, info.reason, machine.Root_Reason.Entry_Export)
		testing.expect(t, out[4].artifact == nil && out[5].artifact == nil)
	}
	for &item in out {object.destroy_artifact(&item.artifact); item = {}}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	completed := false
	for limit in 0..<96 {
		state := Fragment_Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		count, error = emit_reachable_fragments(mem.Allocator{fragment_failure_allocator, &state}, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
		if error == .None {
			testing.expect_value(t, count, 4)
			for &item in out {object.destroy_artifact(&item.artifact); item = {}}
			completed = true
		} else {
			testing.expect_value(t, error, Fragment_Error.Allocation_Failed)
			testing.expect_value(t, count, 0)
			for item in out {testing.expect(t, item == Fragment_Object{})}
		}
		testing.expect_value(t, len(tracker.allocation_map), 0)
		if completed {break}
	}
	testing.expect(t, completed)
}

@(test)
fragment_graph_cleans_prior_objects_when_void_root_is_ineligible :: proc(t: ^testing.T) {
	for item in ([?]struct {convention: string, parameter: bool}{{"odin", false}, {"c", true}}) {
		original, ids, made := fragment_test_artifact(false)
		if !testing.expect(t, made) {continue}
		artifact, fork_error := semantic.fork_artifact(original, context.allocator)
		semantic.destroy_artifact(&original)
		if !testing.expect_value(t, fork_error, semantic.Error.None) {continue}
		root, _ := semantic.symbol_scope(artifact, ids[0])
		params, _ := semantic.artifact_scope(artifact, root, .Block)
		results, _ := semantic.artifact_scope(artifact, root, .Block)
		if item.parameter {
			integer, _ := semantic.artifact_integer(artifact, true, 32)
			_, _ = semantic.artifact_symbol(artifact, "x", params, .Variable, integer, false, {})
		}
		proc_type, _ := semantic.artifact_proc(artifact, params, results, item.convention)
		quiet, _ := semantic.artifact_symbol(artifact, "quiet", root, .Procedure, proc_type, false, {})
		testing.expect_value(t, semantic.artifact_record_empty_procedure(artifact, {quiet, {1, 8, 10}}), semantic.Error.None)
		testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
		bindings := [5]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}, {quiet, "quiet", false}}
		roots := [2]Fragment_Root{{ids[0], .Entry}, {quiet, .Export}}
		tracker: mem.Tracking_Allocator
		mem.tracking_allocator_init(&tracker, context.allocator)
		out: [5]Fragment_Object
		count, error := emit_reachable_fragments(mem.tracking_allocator(&tracker), artifact, roots[:], bindings[:], fragment_test_target(), out[:])
		testing.expect_value(t, error, Fragment_Error.Unsupported)
		testing.expect_value(t, count, 0)
		for &entry in out {testing.expect(t, entry == Fragment_Object{}); object.destroy_artifact(&entry.artifact)}
		testing.expect_value(t, len(tracker.allocation_map), 0)
		mem.tracking_allocator_destroy(&tracker)
		semantic.destroy_artifact(&artifact)
	}
}

@(test)
fragment_graph_retains_void_call_edges_and_cycles :: proc(t: ^testing.T) {
	for cycle in ([2]bool{false, true}) {
		artifact, artifact_error := semantic.create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, semantic.Error.None) {continue}
		root, _ := semantic.artifact_scope(artifact, 0, .Package)
		params, _ := semantic.artifact_scope(artifact, root, .Block)
		results, _ := semantic.artifact_scope(artifact, root, .Block)
		proc_type, _ := semantic.artifact_proc(artifact, params, results, "c")
		ids: [4]semantic.Symbol_ID
		for name, i in ([4]string{"f", "g", "h", "dead"}) {ids[i], _ = semantic.artifact_symbol(artifact, name, root, .Procedure, proc_type, false, {})}
		testing.expect_value(t, semantic.artifact_record_call_return(artifact, {ids[0], ids[1], 0, {1, 0, 1}}), semantic.Error.None)
		testing.expect_value(t, semantic.artifact_record_call_return(artifact, {ids[1], ids[0] if cycle else ids[2], 0, {1, 2, 3}}), semantic.Error.None)
		if !cycle {testing.expect_value(t, semantic.artifact_record_empty_procedure(artifact, {ids[2], {1, 4, 6}}), semantic.Error.None)}
		testing.expect_value(t, semantic.artifact_record_empty_procedure(artifact, {ids[3], {1, 7, 9}}), semantic.Error.None)
		testing.expect_value(t, semantic.publish_artifact(artifact), semantic.Error.None)
		bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}}
		roots := [1]Fragment_Root{{ids[0], .Export}}
		out: [4]Fragment_Object
		count, error := emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
		testing.expect_value(t, error, Fragment_Error.None)
		testing.expect_value(t, count, 2 if cycle else 3)
		for i in 0..<count {
			testing.expect_value(t, out[i].symbol, ids[i])
			testing.expect_value(t, out[i].retained_by, ids[i - 1] if i > 0 else semantic.Symbol_ID(0))
		}
		testing.expect(t, out[3].artifact == nil)
		for &item in out {object.destroy_artifact(&item.artifact); item = {}}
		if !cycle {
			bindings[2].external = true
			count, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
			testing.expect_value(t, error, Fragment_Error.None)
			testing.expect_value(t, count, 2)
			testing.expect(t, out[2].artifact == nil)
			for &item in out {object.destroy_artifact(&item.artifact)}
		}
		semantic.destroy_artifact(&artifact)
	}
}

@(test)
fragment_graph_retains_explicit_roots_reached_as_dependencies :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}}
	roots := [2]Fragment_Root{{ids[0], .Entry}, {ids[2], .Export}}
	out: [4]Fragment_Object
	count, error := emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	if !testing.expect_value(t, error, Fragment_Error.None) {return}
	testing.expect_value(t, count, 3)
	expected_reason := [3]machine.Root_Reason{.Entry, .Dependency, .Export}
	expected_parent := [3]semantic.Symbol_ID{0, ids[0], 0}
	for i in 0..<count {
		testing.expect_value(t, out[i].symbol, ids[i])
		testing.expect_value(t, out[i].retained_by, expected_parent[i])
		info, info_error := object.root_info(out[i].artifact)
		testing.expect_value(t, info_error, object.Error.None)
		testing.expect_value(t, info.reason, expected_reason[i])
		object.destroy_artifact(&out[i].artifact)
		out[i] = {}
	}
	testing.expect(t, out[3] == Fragment_Object{})
	roots[1] = {ids[3], .Export}
	count, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.None)
	testing.expect_value(t, count, 4)
	if count == 4 {
		testing.expect_value(t, out[3].symbol, ids[3])
		testing.expect_value(t, out[3].retained_by, semantic.Symbol_ID(0))
		info, _ := object.root_info(out[3].artifact)
		testing.expect_value(t, info.reason, machine.Root_Reason.Export)
	}
	for &item in out {object.destroy_artifact(&item.artifact); item = {}}
}

@(test)
fragment_graph_combines_entry_and_export_without_duplicate_definitions :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}}
	for reverse in ([2]bool{false, true}) {
		roots := [3]Fragment_Root{{ids[0], .Entry}, {ids[2], .Entry}, {ids[2], .Export}}
		if reverse {roots[1], roots[2] = roots[2], roots[1]}
		out: [4]Fragment_Object
		count, error := emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
		if testing.expect_value(t, error, Fragment_Error.None) {
			testing.expect_value(t, count, 3)
			if count == 3 {
				testing.expect_value(t, out[2].symbol, ids[2])
				testing.expect_value(t, out[2].retained_by, semantic.Symbol_ID(0))
				info, info_error := object.root_info(out[2].artifact)
				testing.expect_value(t, info_error, object.Error.None)
				testing.expect_value(t, info.reason, machine.Root_Reason.Entry_Export)
			}
		}
		for &item in out {object.destroy_artifact(&item.artifact)}
	}
	roots := [2]Fragment_Root{{ids[0], .Entry}, {ids[0], .Export}}
	out: [4]Fragment_Object
	count, error := emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	if testing.expect_value(t, error, Fragment_Error.None) {
		testing.expect_value(t, count, 3)
		if count == 3 {
			info, info_error := object.root_info(out[0].artifact)
			testing.expect_value(t, info_error, object.Error.None)
			testing.expect_value(t, info.reason, machine.Root_Reason.Entry_Export)
		}
	}
	for &item in out {object.destroy_artifact(&item.artifact)}
}

@(test)
fragment_graph_rejects_bad_roots_and_cleans_later_failures :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false, true)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "other", false}}
	roots := [2]Fragment_Root{{ids[3], .Export}, {ids[0], .Entry}}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	out: [4]Fragment_Object
	count, error := emit_reachable_fragments(mem.tracking_allocator(&tracker), artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Unsupported)
	testing.expect_value(t, count, 0)
	for item in out {testing.expect(t, item == Fragment_Object{})}
	testing.expect_value(t, len(tracker.allocation_map), 0)
	roots[1] = roots[0]
	_, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Invalid_Input)
	roots[1] = {ids[0], .Entry}
	bindings[0].external = true
	_, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Invalid_Input)
	_, error = emit_reachable_fragments(context.allocator, artifact, nil, bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Invalid_Input)
}

@(test)
fragment_graph_handles_cycles_and_external_edges :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(true)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [2]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}}
	out: [2]Fragment_Object
	roots := [1]Fragment_Root{{ids[0], .Entry}}
	count, error := emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.None)
	testing.expect_value(t, count, 2)
	for &item in out {object.destroy_artifact(&item.artifact); item = {}}
	cycle_roots := [2]Fragment_Root{{ids[0], .Entry}, {ids[1], .Export}}
	count, error = emit_reachable_fragments(context.allocator, artifact, cycle_roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.None)
	testing.expect_value(t, count, 2)
	if count == 2 {
		info, info_error := object.root_info(out[1].artifact)
		testing.expect_value(t, info_error, object.Error.None)
		testing.expect_value(t, info.reason, machine.Root_Reason.Export)
		testing.expect_value(t, out[1].retained_by, semantic.Symbol_ID(0))
	}
	for &item in out {object.destroy_artifact(&item.artifact); item = {}}
	bindings[1].external = true
	count, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.None)
	testing.expect_value(t, count, 1)
	testing.expect(t, out[0].artifact != nil && out[1].artifact == nil)
	object.destroy_artifact(&out[0].artifact)
}

@(test)
fragment_graph_fails_atomically :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "dead", false}}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	out: [4]Fragment_Object
	roots := [1]Fragment_Root{{ids[0], .Export}}
	count, error := emit_reachable_fragments(mem.tracking_allocator(&tracker), artifact, roots[:], bindings[:], fragment_test_target(), out[:1])
	testing.expect_value(t, error, Fragment_Error.Capacity)
	testing.expect_value(t, count, 0)
	testing.expect(t, out[0] == Fragment_Object{})
	testing.expect_value(t, len(tracker.allocation_map), 0)
	count, error = emit_reachable_fragments(mem.tracking_allocator(&tracker), artifact, roots[:], bindings[:2], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Invalid_Input)
	testing.expect_value(t, count, 0)
	for item in out {testing.expect(t, item == Fragment_Object{})}
	testing.expect_value(t, len(tracker.allocation_map), 0)
	bindings[2].link_name = "g"
	_, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Invalid_Input)
	bindings[2].link_name = "h"
	_, error = emit_reachable_fragments(mem.nil_allocator(), artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Allocation_Failed)
	for item in out {testing.expect(t, item == Fragment_Object{})}
	roots[0].reason = ir.Root_Reason.Dependency
	_, error = emit_reachable_fragments(context.allocator, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Invalid_Input)
	roots[0].reason = .Export
	unhandled, unhandled_ids, unhandled_ok := fragment_test_artifact(false, true)
	if !testing.expect(t, unhandled_ok) {return}
	defer semantic.destroy_artifact(&unhandled)
	unhandled_bindings := [3]Fragment_Binding{{unhandled_ids[0], "f", false}, {unhandled_ids[1], "g", false}, {unhandled_ids[2], "h", false}}
	roots[0].symbol = unhandled_ids[0]
	count, error = emit_reachable_fragments(mem.tracking_allocator(&tracker), unhandled, roots[:], unhandled_bindings[:], fragment_test_target(), out[:])
	testing.expect_value(t, error, Fragment_Error.Unsupported)
	testing.expect_value(t, count, 0)
	for item in out {testing.expect(t, item == Fragment_Object{})}
	testing.expect_value(t, len(tracker.allocation_map), 0)
}

@(test)
fragment_graph_releases_every_partial_allocation :: proc(t: ^testing.T) {
	artifact, ids, made := fragment_test_artifact(false)
	if !testing.expect(t, made) {return}
	defer semantic.destroy_artifact(&artifact)
	bindings := [4]Fragment_Binding{{ids[0], "f", false}, {ids[1], "g", false}, {ids[2], "h", false}, {ids[3], "other", false}}
	roots := [2]Fragment_Root{{ids[0], .Export}, {ids[3], .Export}}
	tracker: mem.Tracking_Allocator
	mem.tracking_allocator_init(&tracker, context.allocator)
	defer mem.tracking_allocator_destroy(&tracker)
	completed := false
	for limit in 0..<64 {
		state := Fragment_Failure_Allocator{mem.tracking_allocator(&tracker), limit}
		out: [4]Fragment_Object
		count, error := emit_reachable_fragments(mem.Allocator{fragment_failure_allocator, &state}, artifact, roots[:], bindings[:], fragment_test_target(), out[:])
		if error == .None {
			testing.expect_value(t, count, 4)
			for &item in out {object.destroy_artifact(&item.artifact); item = {}}
			completed = true
		} else {
			testing.expect_value(t, error, Fragment_Error.Allocation_Failed)
			testing.expect_value(t, count, 0)
			for item in out {testing.expect(t, item == Fragment_Object{})}
		}
		testing.expect_value(t, len(tracker.allocation_map), 0)
		if completed {break}
	}
	testing.expect(t, completed)
}
