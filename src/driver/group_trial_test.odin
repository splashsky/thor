package driver

import "core:mem"
import "core:testing"
import "../parser"
import "../semantic"
import "../syntax"

@(test)
trial_state_isolates_mutable_context :: proc(t: ^testing.T) {
	artifact, _ := semantic.create_artifact(context.allocator)
	defer semantic.destroy_artifact(&artifact)
	root, _ := semantic.artifact_scope(artifact, 0, .Package)
	integer, _ := semantic.artifact_integer(artifact, true, 0)
	symbol, _ := semantic.artifact_symbol(artifact, "x", root, .Variable, 0, false, {})
	stubbed := make(map[semantic.Symbol_ID]bool, context.allocator)
	defer delete(stubbed)
	stubbed[symbol] = true
	nodes := [?]syntax.Node{{kind = .Identifier_Expression}}
	generic := [?]Generic_Sig{{set = true, walked_count = 1}}
	labels := make([dynamic]Body_Label, 0, 1, context.allocator)
	defer delete(labels)
	append(&labels, Body_Label{name = "outer"})
	walker := Body_Walker{labels = labels, active = nodes[:]}
	original := Check_State{artifact = artifact, allocator = context.allocator, active = nodes[:], nodes = nodes[:], stubbed = stubbed, generics = generic[:], generic_record = &generic[0], or_walker = &walker}
	walker.state = &original
	arena: mem.Dynamic_Arena
	mem.dynamic_arena_init(&arena, context.allocator, context.allocator)
	defer mem.dynamic_arena_destroy(&arena)
	allocator := mem.dynamic_arena_allocator(&arena)
	trial: Check_State
	if !testing.expect(t, clone_trial_state(&original, &trial, allocator), "trial state cloned") { return }
	defer parser.destroy_expression_workspace(&trial.workspace)
	defer semantic.destroy_artifact(&trial.artifact)
	trial.active[0].kind = .Operator
	trial.stubbed[symbol] = false
	trial.generics[0].walked_count = 2
	trial.or_walker.labels[0].name = "trial"
	testing.expect_value(t, semantic.artifact_assign_symbol_type(trial.artifact, symbol, integer), semantic.Error.None)
	testing.expect_value(t, nodes[0].kind, syntax.Kind.Identifier_Expression)
	testing.expect(t, stubbed[symbol], "original map remains unchanged")
	testing.expect_value(t, generic[0].walked_count, 1)
	testing.expect_value(t, walker.labels[0].name, "outer")
	testing.expect(t, trial.generic_record == &trial.generics[0], "generic record points into cloned storage")
	testing.expect(t, trial.or_walker.state == &trial, "walker points into cloned state")
	original_type, _ := semantic.symbol_type(artifact, symbol)
	testing.expect_value(t, original_type, semantic.Type_ID(0))
}
