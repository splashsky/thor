package driver

import "core:mem"
import "../semantic"
import "../parser"

@(private="package")
clone_trial_slice :: proc(items: []$T, allocator: mem.Allocator) -> (out: []T, ok: bool) {
	if len(items) == 0 { return nil, true }
	out = make([]T, len(items), allocator)
	if out == nil { return nil, false }
	copy(out, items)
	return out, true
}

@(private="package")
clone_trial_map :: proc(items: $M/map[$K]$V, allocator: mem.Allocator) -> (out: M, ok: bool) {
	if items == nil { return nil, true }
	out = make(M, max(1, len(items)), allocator)
	if out == nil { return nil, false }
	for key, value in items { out[key] = value }
	return out, true
}

@(private="package")
clone_trial_dynamic :: proc(items: [dynamic]$T, allocator: mem.Allocator) -> (out: [dynamic]T, ok: bool) {
	if items == nil { return nil, true }
	out = make([dynamic]T, 0, max(1, len(items)), allocator)
	if out == nil { return nil, false }
	for item in items { append(&out, item) }
	return out, true
}

// The caller owns the supplied arena and destroys the fork and parser
// workspace before destroying it. Borrowed source text stays immutable.
@(private="package")
clone_trial_state :: proc(original: ^Check_State, trial: ^Check_State, allocator: mem.Allocator) -> bool {
	trial^ = original^
	fork, fork_error := semantic.fork_artifact(original.artifact, allocator)
	if fork_error != .None { return false }
	trial.artifact = fork
	trial.allocator = allocator
	workspace, workspace_error := parser.create_expression_workspace(max(1, len(original.tokens)), allocator)
	if workspace_error != .None { semantic.destroy_artifact(&trial.artifact); return false }
	trial.workspace = workspace
	ok := true
	trial.nodes, ok = clone_trial_slice(original.nodes, allocator); if !ok { return false }
	trial.active, ok = clone_trial_slice(original.active, allocator); if !ok { return false }
	trial.messages, ok = clone_trial_slice(original.messages, allocator); if !ok { return false }
	trial.labels, ok = clone_trial_slice(original.labels, allocator); if !ok { return false }
	trial.notes, ok = clone_trial_slice(original.notes, allocator); if !ok { return false }
	trial.pool, ok = clone_trial_slice(original.pool, allocator); if !ok { return false }
	trial.digits, ok = clone_trial_slice(original.digits, allocator); if !ok { return false }
	trial.strings, ok = clone_trial_slice(original.strings, allocator); if !ok { return false }
	trial.decls, ok = clone_trial_slice(original.decls, allocator); if !ok { return false }
	trial.symbols, ok = clone_trial_slice(original.symbols, allocator); if !ok { return false }
	trial.done, ok = clone_trial_slice(original.done, allocator); if !ok { return false }
	trial.generics, ok = clone_trial_slice(original.generics, allocator); if !ok { return false }
	trial.groups, ok = clone_trial_slice(original.groups, allocator); if !ok { return false }
	for i in 0..<len(trial.generics) {
		trial.generics[i].params, ok = clone_trial_slice(original.generics[i].params, allocator); if !ok { return false }
		trial.generics[i].vars, ok = clone_trial_slice(original.generics[i].vars, allocator); if !ok { return false }
		trial.generics[i].lengths, ok = clone_trial_slice(original.generics[i].lengths, allocator); if !ok { return false }
	}
	for i in 0..<len(trial.groups) {
		trial.groups[i].members, ok = clone_trial_slice(original.groups[i].members, allocator); if !ok { return false }
		trial.groups[i].entries, ok = clone_trial_slice(original.groups[i].entries, allocator); if !ok { return false }
	}
	for i in 0..<len(trial.decls) {
		trial.decls[i].attr_nodes, ok = clone_trial_slice(original.decls[i].attr_nodes, allocator); if !ok { return false }
	}
	trial.const_values, ok = clone_trial_map(original.const_values, allocator); if !ok { return false }
	trial.unaddressable, ok = clone_trial_map(original.unaddressable, allocator); if !ok { return false }
	trial.stubbed, ok = clone_trial_map(original.stubbed, allocator); if !ok { return false }
	trial.optional_procs, ok = clone_trial_map(original.optional_procs, allocator); if !ok { return false }
	trial.require_results, ok = clone_trial_map(original.require_results, allocator); if !ok { return false }
	trial.deprecated, ok = clone_trial_map(original.deprecated, allocator); if !ok { return false }
	trial.matrix_dims, ok = clone_trial_map(original.matrix_dims, allocator); if !ok { return false }
	trial.select.whens, ok = clone_trial_slice(original.select.whens, allocator); if !ok { return false }
	trial.select.libs, ok = clone_trial_slice(original.select.libs, allocator); if !ok { return false }
	trial.select.bufs, ok = clone_trial_slice(original.select.bufs, allocator); if !ok { return false }
	trial.select.pending, ok = clone_trial_slice(original.select.pending, allocator); if !ok { return false }
	for i in 0..<len(trial.select.bufs) {
		trial.select.bufs[i], ok = clone_trial_slice(original.select.bufs[i], allocator); if !ok { return false }
	}
	for i in 0..<len(trial.select.whens) {
		trial.select.whens[i].nodes, ok = clone_trial_slice(original.select.whens[i].nodes, allocator); if !ok { return false }
	}
	if original.generic_record != nil {
		trial.generic_record = new(Generic_Sig, allocator)
		if trial.generic_record == nil { return false }
		trial.generic_record^ = original.generic_record^
		trial.generic_record.params, ok = clone_trial_slice(original.generic_record.params, allocator); if !ok { return false }
		trial.generic_record.vars, ok = clone_trial_slice(original.generic_record.vars, allocator); if !ok { return false }
		trial.generic_record.lengths, ok = clone_trial_slice(original.generic_record.lengths, allocator); if !ok { return false }
		for i in 0..<len(original.generics) {
			if original.generic_record == &original.generics[i] { trial.generic_record = &trial.generics[i]; break }
		}
	}
	if original.or_walker != nil {
		trial.or_walker = new(Body_Walker, allocator)
		if trial.or_walker == nil { return false }
		trial.or_walker^ = original.or_walker^
		trial.or_walker.state = trial
		trial.or_walker.scratch = allocator
		trial.or_walker.active, ok = clone_trial_slice(original.or_walker.active, allocator); if !ok { return false }
		trial.or_walker.declared, ok = clone_trial_dynamic(original.or_walker.declared, allocator); if !ok { return false }
		trial.or_walker.blocks, ok = clone_trial_dynamic(original.or_walker.blocks, allocator); if !ok { return false }
		trial.or_walker.cases, ok = clone_trial_dynamic(original.or_walker.cases, allocator); if !ok { return false }
		trial.or_walker.labels, ok = clone_trial_dynamic(original.or_walker.labels, allocator); if !ok { return false }
		trial.or_walker.label_names, ok = clone_trial_dynamic(original.or_walker.label_names, allocator); if !ok { return false }
		for i in 0..<len(trial.or_walker.blocks) {
			trial.or_walker.blocks[i], ok = clone_trial_slice(original.or_walker.blocks[i], allocator); if !ok { return false }
		}
		for i in 0..<len(trial.or_walker.cases) {
			trial.or_walker.cases[i], ok = clone_trial_slice(original.or_walker.cases[i], allocator); if !ok { return false }
		}
	}
	return true
}

@(private="package")
destroy_trial_state :: proc(trial: ^Check_State) {
	parser.destroy_expression_workspace(&trial.workspace)
	semantic.destroy_artifact(&trial.artifact)
}
