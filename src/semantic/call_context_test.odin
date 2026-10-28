package semantic

import "../diagnostic"
import "core:testing"

@(test)
group_contextual_outcomes_preserve_ordinary_argument_ranking :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	array_int, _ := artifact_array(artifact, integer, 1)
	array_bool, _ := artifact_array(artifact, boolean, 1)
	a := call_proc(t, artifact, {"x", "y"}, {array_int, boolean}, {}, integer)
	b := call_proc(t, artifact, {"x", "y"}, {array_bool, integer}, {}, integer)
	fits_a := [?]bool{true, false}
	fits_b := [?]bool{false, false}
	members := [?]Call_Group_Member{
		{proc_type = a, name = "a", signature = "proc(x: [1]int, y: bool)", composite_fits = fits_a[:]},
		{proc_type = b, name = "b", signature = "proc(x: [1]bool, y: int)", composite_fits = fits_b[:]},
	}
	args := [?]Call_Argument{{is_composite = true, spelling = "{1}"}, call_int_arg(t, artifact, "1")}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	text: [2048]u8
	_, winner, _, count, err := check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, winner, b)
	members[0].composite_fits = nil
	_, _, _, _, err = check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.Invalid_Value)
}

@(test)
group_contextual_ties_render_written_literal :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	array, _ := artifact_array(artifact, integer, 1)
	a := call_proc(t, artifact, {"x"}, {array}, {}, 0)
	b := call_proc(t, artifact, {"x"}, {array}, {}, 0)
	fits := [?]bool{false}
	members := [?]Call_Group_Member{
		{proc_type = a, name = "a", signature = "proc(x: [1]int)", composite_fits = fits[:]},
		{proc_type = b, name = "b", signature = "proc(x: [1]int)", composite_fits = fits[:]},
	}
	args := [?]Call_Argument{{is_composite = true, spelling = "{true}"}}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	text: [2048]u8
	_, _, _, count, err := check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].message, "Ambiguous procedure group call 'f' that match with the given arguments")
	testing.expect_value(t, messages[0].notes[1], "\t • {true} (untyped)")
}

@(test)
group_contextual_fit_breaks_tie_and_named_failures_render :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	array_int, _ := artifact_array(artifact, integer, 1)
	array_bool, _ := artifact_array(artifact, boolean, 1)
	a := call_proc(t, artifact, {"x"}, {array_int}, {}, 0)
	b := call_proc(t, artifact, {"x"}, {array_bool}, {}, 0)
	fits_a := [?]bool{true}
	fits_b := [?]bool{false}
	members := [?]Call_Group_Member{
		{proc_type = a, name = "a", signature = "proc(x: [1]int)", composite_fits = fits_a[:]},
		{proc_type = b, name = "b", signature = "proc(x: [1]bool)", composite_fits = fits_b[:]},
	}
	args := [?]Call_Argument{{name = "x", is_composite = true, spelling = "{1}"}}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	text: [2048]u8
	_, winner, _, count, err := check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, winner, a)
	args[0].name = "missing"
	_, _, _, count, err = check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, messages[0].notes[1], "\t • missing = {1} (untyped)")
}

@(test)
group_contextual_fit_precedes_successful_numeric_conversion_score :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	i64, _ := artifact_integer(artifact, true, 64)
	f64, _ := artifact_float(artifact, 64)
	boolean, _ := artifact_type(artifact, .Boolean)
	array_int, _ := artifact_array(artifact, i64, 1)
	array_bool, _ := artifact_array(artifact, boolean, 1)
	a := call_proc(t, artifact, {"x", "y"}, {array_int, i64}, {}, i64)
	b := call_proc(t, artifact, {"x", "y"}, {array_bool, f64}, {}, boolean)
	fits_a := [?]bool{false, false}
	fits_b := [?]bool{true, false}
	members := [?]Call_Group_Member{
		{proc_type = a, name = "a", signature = "proc(x: [1]i64, y: i64)", composite_fits = fits_a[:]},
		{proc_type = b, name = "b", signature = "proc(x: [1]bool, y: f64)", composite_fits = fits_b[:]},
	}
	args := [?]Call_Argument{{is_composite = true, spelling = "{true}"}, call_int_arg(t, artifact, "1")}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	text: [2048]u8
	answer, winner, _, count, err := check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 0)
	testing.expect_value(t, winner, b)
	testing.expect_value(t, answer.type, boolean)
}

@(test)
group_contextual_fit_precedes_close_boolean_conversion :: proc(t: ^testing.T) {
	artifact, _ := create_artifact(context.allocator)
	defer destroy_artifact(&artifact)
	integer, _ := artifact_integer(artifact, true, 0)
	boolean, _ := artifact_type(artifact, .Boolean)
	array_int, _ := artifact_array(artifact, integer, 1)
	array_bool, _ := artifact_array(artifact, boolean, 1)
	a := call_proc(t, artifact, {"x", "y"}, {array_int, boolean}, {}, 0)
	b := call_proc(t, artifact, {"x", "y"}, {array_bool, integer}, {}, 0)
	fits_a := [?]bool{false, false}
	fits_b := [?]bool{true, false}
	members := [?]Call_Group_Member{
		{proc_type = a, name = "a", signature = "proc(x: [1]int, y: bool)", composite_fits = fits_a[:]},
		{proc_type = b, name = "b", signature = "proc(x: [1]bool, y: int)", composite_fits = fits_b[:]},
	}
	false_value := operator_bool_const(t, artifact, 0, false)
	args := [?]Call_Argument{{is_composite = true, spelling = "{false}"}, {value = {constant = false_value}, spelling = "false"}}
	messages: [8]diagnostic.Message
	labels: [8]diagnostic.Label
	text: [2048]u8
	_, winner, _, count, err := check_call_group(artifact, "f", members[:], args[:], {}, {}, call_description(), context.allocator, messages[:], labels[:], text[:])
	testing.expect_value(t, err, Error.None)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, winner, b)
	testing.expect_value(t, messages[0].message, "Cannot convert untyped value 'false' to 'int' from 'untyped bool' - Did you want '{}'?")
}
