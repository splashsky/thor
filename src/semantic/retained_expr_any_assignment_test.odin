package semantic

import "../syntax"
import "core:testing"

// Reference: m3runtime_any_assignment and m3runtime_any_assignment_wrapped.
@(test)
retained_any_component_writable_provenance :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	checker, _ := create_retained_checker(artifact, context.allocator)
	defer destroy_retained_checker(&checker)
	file, _ := artifact_scope(artifact, 0, .File)
	scope, _ := artifact_scope(artifact, file, .Procedure)
	any, _ := retained_typed_basic(artifact, .Any)
	local, _ := artifact_symbol(artifact, "local", scope, .Variable, any, false, {})
	parameter, _ := artifact_symbol(artifact, "parameter", scope, .Variable, any, false, {})
	testing.expect_value(t, retained_register_lexical_operand(checker, local, .Variable), Error.None)
	testing.expect_value(t, retained_register_lexical_operand(checker, parameter, .Value), Error.None)
	input := Retained_Check_Input{checker = checker, scope = scope, node = 1}
	node := syntax.Node{span = {1, 0, 1}}
	for example in ([?]struct {base: Retained_Operand, indirect, writable: bool}{
		{{mode = .Variable, type = any, symbol = local}, false, true},
		{{mode = .Value, type = any, symbol = parameter}, false, false},
		{{mode = .Variable, type = any, writable_indirect = true}, false, true},
		{{mode = .Value, type = any}, true, true},
	}) {
		result, error := retained_any_selector(input, nil, node, example.base, example.indirect, "id")
		testing.expect_value(t, error, Error.None)
		testing.expect_value(t, result.writable_indirect, example.writable)
	}
}
