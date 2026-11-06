package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3runtime_map_membership and m3runtime_map_membership_invalid.
@(test)
retained_map_membership_checks_key_and_keeps_helpers :: proc(t: ^testing.T) {
	for example in ([?]struct {pointer, invalid, use_dynamic, bedrock, missing, invert, enum_key, set, enum_source, same_repr, source_constant: bool}{
		{}, {pointer = true}, {invalid = true}, {use_dynamic = true}, {bedrock = true}, {missing = true},
		{invert = true}, {invert = true, invalid = true},
		{enum_key = true, invalid = true}, {enum_key = true, invalid = true, invert = true},
		{enum_key = true, invalid = true, set = true}, {enum_key = true, invalid = true, set = true, invert = true},
		{enum_key = true, invalid = true, enum_source = true, same_repr = true},
		{enum_key = true, invalid = true, enum_source = true, set = true, invert = true},
		{enum_key = true, invalid = true, enum_source = true, same_repr = true, source_constant = true},
	}) {
		spelling := "x not_in s" if example.invert else "x in s"
		op_end: u64 = 8 if example.invert else 4
		end := op_end + 2
		operator := type_of((syntax.Token{}).kind).Kw_Not_In if example.invert else type_of((syntax.Token{}).kind).Kw_In
		snapshot, _ := source.create_snapshot(1, "input", spelling, context.allocator)
		defer source.destroy_snapshot(&snapshot)
		tokens := [?]syntax.Token{
			{kind = .Identifier, span = {1, 0, 1}}, {kind = operator, span = {1, 2, op_end}},
			{kind = .Identifier, span = {1, op_end + 1, end}}, {kind = .EOF, span = {1, end, end}},
		}
		nodes := [?]syntax.Node{
			{kind = .File, span = {1, 0, end}, tokens = {0, 4}},
			{kind = .Binary_Expression, parent = 1, span = {1, 0, end}, tokens = {0, 3}},
			{kind = .Identifier_Expression, parent = 2, span = {1, 0, 1}, tokens = {0, 1}},
			{kind = .Operator, parent = 2, span = {1, 2, op_end}, tokens = {1, 2}},
			{kind = .Identifier_Expression, parent = 2, span = {1, op_end + 1, end}, tokens = {2, 3}},
		}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:], nodes[:], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, _ := create_artifact(context.allocator)
		checker, _ := create_retained_checker(artifact, context.allocator)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		scope, _ := artifact_scope(artifact, universe, .Package)
		runtime, _ := artifact_scope(artifact, universe, .Package)
		description := target.windows_amd64()
		testing.expect_value(t, retained_initialize_universe(checker, universe, description, {}), Error.None)
		integer, _ := retained_typed_basic(artifact, .Int)
		value_type, _ := retained_typed_basic(artifact, .String)
		key_target := integer
		if example.enum_key {
			members, _ := artifact_scope(artifact, scope, .Block)
			enum_type, _ := retained_enum_type(artifact, members, integer, description)
			key_target, _ = artifact_distinct(artifact, enum_type)
			_, _ = artifact_symbol(artifact, "E", scope, .Type_Name, key_target, false, {})
			_, add_error := retained_enum_add(artifact, enum_type, key_target, "A", exact_test_int("0"), false, {}, description, context.allocator)
			testing.expect_value(t, add_error, Error.None)
			testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
		}
		mapping: Type_ID
		if example.set {
			mapping, _ = retained_enum_bit_set(artifact, key_target, 0, description, context.allocator)
		} else {
			mapping, _ = artifact_map(artifact, key_target, value_type)
		}
		if example.pointer {mapping, _ = artifact_pointer(artifact, mapping)}
		key_type := integer
		if example.invalid && !example.enum_key {key_type, _ = retained_typed_basic(artifact, .F64)}
		if example.enum_source {
			members, _ := artifact_scope(artifact, scope, .Block)
			backing := integer
			if !example.same_repr {backing, _ = retained_typed_basic(artifact, .I8)}
			enum_type, _ := retained_enum_type(artifact, members, backing, description)
			key_type, _ = artifact_distinct(artifact, enum_type)
			_, _ = artifact_symbol(artifact, "F", scope, .Type_Name, key_type, false, {})
			_, add_error := retained_enum_add(artifact, enum_type, key_type, "A", exact_test_int("0"), false, {}, description, context.allocator)
			testing.expect_value(t, add_error, Error.None)
			testing.expect_value(t, retained_enum_finish(artifact, enum_type), Error.None)
		}
		data := (^Retained_Checker_Data)(checker)
		key_operand := Retained_Operand{mode = .Variable, type = key_type}
		key_kind := Symbol_Kind.Variable
		if example.source_constant {
			key_kind, key_operand.mode = .Constant, .Constant
			key_operand.exact, _ = retained_store_exact(data, 0, exact_test_int("0"))
		}
		_, _ = retained_universe_add(data, "x", key_kind, key_operand)
		_, _ = retained_universe_add(data, "s", .Variable, {mode = .Variable, type = mapping})
		params, _ := artifact_scope(artifact, runtime, .Block)
		results, _ := artifact_scope(artifact, runtime, .Block)
		procedure, _ := retained_proc_type(artifact, params, results, "contextless")
		helpers: [2]Symbol_ID
		helper_count := 0
		if !example.bedrock && !example.missing && !example.set {
			names := [2]string{"map_desired_position", "map_probe_distance"}
			helper_count = 2
			if example.use_dynamic {names[0], helper_count = "__dynamic_map_get", 1}
			for name, index in names[:helper_count] {
				helpers[index], _ = artifact_symbol(artifact, name, runtime, .Procedure, procedure, false, {})
			}
		}
		owner, _ := artifact_symbol(artifact, "owner", scope, .Procedure, procedure, false, {})
		messages: [2]diagnostic.Message
		notes: [2]string
		text: [256]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], notes = notes[:], text = text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = 2, snapshot = snapshot,
			description = description, scratch = context.allocator, diagnostics = &sink,
			runtime_scope = runtime, retention_owner = owner, dynamic_map_calls = example.use_dynamic,
			options = {bedrock = example.bedrock},
		}
		report: Uncovered_Report
		result, error := check_retained_expression(input, &report)
		if example.missing {
			testing.expect_value(t, error, Error.Uncovered_Construct)
		} else if testing.expect_value(t, error, Error.None) {
			if example.invalid {
				testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
				if testing.expect_value(t, sink.message_count, 1) {
					testing.expect_value(t, messages[0].primary, nodes[2].span)
					message := "Cannot assign value 'x' of type 'f64' to 'int' in map 'not_in'" if example.invert else
					           "Cannot assign value 'x' of type 'f64' to 'int' in map 'in'"
					if example.enum_key {
						message = "Cannot assign value 'x' of type 'int' to 'E' in map 'not_in'" if example.invert else
						          "Cannot assign value 'x' of type 'int' to 'E' in map 'in'"
						if example.set {
							message = "Cannot assign value 'x' of type 'int' to 'E' in bit_set 'not_in'" if example.invert else
							          "Cannot assign value 'x' of type 'int' to 'E' in bit_set 'in'"
						}
						if example.enum_source {
							message = "Cannot assign value 'x' of type 'F' to 'E' in map 'in'"
							if example.set {message = "Cannot assign value 'x' of type 'F' to 'E' in bit_set 'not_in'"}
							testing.expect_value(t, len(messages[0].notes), 1 if example.same_repr else 0)
							if example.same_repr && len(messages[0].notes) == 1 {
								testing.expect_value(t, messages[0].notes[0], "\tSuggestion: The expression may be directly casted to type E")
							}
						}
					}
					testing.expect_value(t, messages[0].message, message)
				}
			} else {
				testing.expect_value(t, result.mode, Addressing_Mode.Value)
				basic, basic_error := retained_basic_info(artifact, result.type)
				testing.expect_value(t, basic_error, Error.None)
				testing.expect_value(t, basic.untyped, Retained_Untyped_Kind.Bool)
			}
			count, count_error := retention_dependency_count(artifact)
			testing.expect_value(t, count_error, Error.None)
			if testing.expect_value(t, count, helper_count) {
				for helper, index in helpers[:helper_count] {
					dependency, dependency_error := retention_dependency_at(artifact, index)
					testing.expect_value(t, dependency_error, Error.None)
					testing.expect_value(t, dependency.owner, owner)
					testing.expect_value(t, dependency.symbol, helper)
					testing.expect_value(t, dependency.reason, Retention_Dependency_Reason.Runtime_Support)
				}
			}
		}
		destroy_retained_checker(&checker)
		destroy_artifact(&artifact)
	}
}
