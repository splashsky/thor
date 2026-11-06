package semantic

import "../diagnostic"
import "../source"
import "../syntax"
import "../target"
import "core:testing"

// Reference: m3expr_compound_integer, m3expr_compound_zero,
// m3expr_compound_zero_option, m3expr_compound_zero_feature,
// m3expr_compound_overflow, m3numeric_compound_shift,
// m3numeric_compound_shift_negative, m3numeric_compound_float,
// m3numeric_wide_compound and m3runtime_compound_bit_set.
@(test)
retained_compound_binary_preserves_rhs_and_real_spans :: proc(t: ^testing.T) {
	RHS_Kind :: enum {Untyped, Mismatch, Matching, Runtime, Unsigned_Runtime, Float_Runtime, Float_Untyped, Wide_Value, Wide_Runtime, Set_Constant, Set_Runtime, Set_Mismatch}
	for example in ([?]struct {
		text: string,
		operator: syntax.Token,
		value: string,
		rhs: RHS_Kind,
		zero_policy: Integer_Division_By_Zero,
		message: string,
		error: Error,
		tagged: bool,
	}{
		{"x+=y", {kind = .Add_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x-=y", {kind = .Subtract_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x*=y", {kind = .Multiply_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x/=y", {kind = .Divide_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x%=y", {kind = .Remainder_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x%%=y", {kind = .Modulo_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x+=y", {kind = .Add_Assign}, "1", .Matching, .Unspecified, "", .None, false},
		{"x+=y", {kind = .Add_Assign}, "1", .Runtime, .Unspecified, "", .None, false},
		{"x*=y", {kind = .Multiply_Assign}, "1", .Float_Runtime, .Unspecified, "", .None, false},
		{"x/=y", {kind = .Divide_Assign}, "0", .Float_Untyped, .Unspecified, "", .None, false},
		{"x%=y", {kind = .Remainder_Assign}, "1", .Float_Untyped, .Unspecified, "", .Uncovered_Construct, false},
		{"x-=y", {kind = .Subtract_Assign}, "1", .Wide_Value, .Unspecified, "", .None, false},
		{"x*=y", {kind = .Multiply_Assign}, "1", .Wide_Value, .Unspecified, "", .None, false},
		{"x/=y", {kind = .Divide_Assign}, "1", .Wide_Value, .Unspecified, "", .Uncovered_Construct, false},
		{"x/=y", {kind = .Divide_Assign}, "1", .Wide_Runtime, .Unspecified, "", .Uncovered_Construct, false},
		{"x/=y", {kind = .Divide_Assign}, "0", .Untyped, .Unspecified, "Division by zero not allowed", .None, false},
		{"x%=y", {kind = .Remainder_Assign}, "0", .Untyped, .Unspecified, "Division by zero through '%' not allowed", .None, false},
		{"x%%=y", {kind = .Modulo_Assign}, "0", .Untyped, .Unspecified, "Division by zero through '%%' not allowed", .None, false},
		{"x/=y", {kind = .Divide_Assign}, "0", .Untyped, .Zero, "", .None, false},
		{"x+=y", {kind = .Add_Assign}, "128", .Untyped, .Unspecified, "", .Uncovered_Construct, false},
		{"x+=y", {kind = .Add_Assign}, "1", .Mismatch, .Unspecified, "", .Uncovered_Construct, false},
		{"x+=y", {kind = .Add_Assign}, "1", .Set_Constant, .Unspecified, "", .None, false},
		{"x-=y", {kind = .Subtract_Assign}, "1", .Set_Constant, .Unspecified, "", .None, false},
		{"x&=y", {kind = .And_Assign}, "1", .Set_Runtime, .Unspecified, "", .None, false},
		{"x|=y", {kind = .Or_Assign}, "1", .Set_Constant, .Unspecified, "", .None, false},
		{"x~=y", {kind = .Xor_Assign}, "1", .Set_Runtime, .Unspecified, "", .None, false},
		{"x&~=y", {kind = .And_Not_Assign}, "1", .Set_Constant, .Unspecified, "", .None, false},
		{"x*=y", {kind = .Multiply_Assign}, "1", .Set_Constant, .Unspecified, "", .Uncovered_Construct, false},
		{"x+=y", {kind = .Add_Assign}, "1", .Set_Mismatch, .Unspecified, "", .Uncovered_Construct, false},
		{"x<<=y", {kind = .Shift_Left_Assign}, "1", .Untyped, .Unspecified, "", .None, false},
		{"x<<=y", {kind = .Shift_Left_Assign}, "1024", .Untyped, .Unspecified, "", .None, false},
		{"x>>=y", {kind = .Shift_Right_Assign}, "1", .Unsigned_Runtime, .Unspecified, "", .None, false},
		{"x>>=y", {kind = .Shift_Right_Assign}, "-1", .Untyped, .Unspecified, "Shift amount 'y' cannot be negative", .None, false},
		{"x>>=y", {kind = .Shift_Right_Assign}, "1025", .Untyped, .Unspecified, "Shift amount 'y' must be <= 1024", .None, false},
		{"x<<=y", {kind = .Shift_Left_Assign}, "1", .Runtime, .Unspecified, "", .Uncovered_Construct, false},
		{"x/=y", {kind = .Divide_Assign}, "0", .Untyped, .Unspecified, "", .Uncovered_Construct, true},
	}) {
		text := example.text
		tag_count := 0
		if example.tagged {
			text = "#+feature integer-division-by-zero:zero\nx/=y"
			tag_count = 1
		}
		length := u64(len(text))
		start := length - u64(len(example.text))
		op_end := length - 1
		snapshot, snapshot_error := source.create_snapshot(1, "input", text, context.allocator)
		if !testing.expect_value(t, snapshot_error, source.Error.None) {return}
		defer source.destroy_snapshot(&snapshot)
		operator := example.operator
		operator.span = {1, start + 1, op_end}
		operator.origin = auto_cast(1 + tag_count)
		tokens: [5]syntax.Token
		if example.tagged {tokens[0] = {kind = .File_Tag, span = {1, 0, start - 1}}}
		tokens[tag_count] = {kind = .Identifier, span = {1, start, start + 1}, origin = auto_cast(tag_count)}
		tokens[tag_count + 1] = operator
		tokens[tag_count + 2] = {kind = .Identifier, span = {1, op_end, length}, origin = auto_cast(tag_count + 2)}
		tokens[tag_count + 3] = {kind = .EOF, span = {1, length, length}, origin = auto_cast(tag_count + 3)}
		assignment := syntax.Node_ID(2 + tag_count)
		left_id, right_id := assignment + 2, assignment + 5
		nodes: [8]syntax.Node
		nodes[0] = {kind = .File, span = {1, 0, length}, tokens = {0, auto_cast(4 + tag_count)}}
		if example.tagged {nodes[1] = {kind = .File_Tag, parent = 1, span = tokens[0].span, tokens = {0, 1}}}
		nodes[1 + tag_count] = {kind = .Assignment_Statement, parent = 1, span = {1, start, length}, tokens = {auto_cast(tag_count), auto_cast(tag_count + 3)}}
		nodes[2 + tag_count] = {kind = .Expression_List, parent = assignment, span = {1, start, start + 1}, tokens = {auto_cast(tag_count), auto_cast(tag_count + 1)}}
		nodes[3 + tag_count] = {kind = .Identifier_Expression, parent = assignment + 1, span = {1, start, start + 1}, tokens = {auto_cast(tag_count), auto_cast(tag_count + 1)}}
		nodes[4 + tag_count] = {kind = .Operator, parent = assignment, span = operator.span, tokens = {auto_cast(tag_count + 1), auto_cast(tag_count + 2)}}
		nodes[5 + tag_count] = {kind = .Expression_List, parent = assignment, span = {1, op_end, length}, tokens = {auto_cast(tag_count + 2), auto_cast(tag_count + 3)}}
		nodes[6 + tag_count] = {kind = .Identifier_Expression, parent = assignment + 4, span = {1, op_end, length}, tokens = {auto_cast(tag_count + 2), auto_cast(tag_count + 3)}}
		tree, tree_error := syntax.create_tree(snapshot, tokens[:4 + tag_count], nodes[:7 + tag_count], context.allocator)
		if !testing.expect_value(t, tree_error, syntax.Error.None) {return}
		defer syntax.destroy_tree(&tree)
		artifact, artifact_error := create_artifact(context.allocator)
		if !testing.expect_value(t, artifact_error, Error.None) {return}
		defer destroy_artifact(&artifact)
		checker, checker_error := create_retained_checker(artifact, context.allocator)
		if !testing.expect_value(t, checker_error, Error.None) {return}
		defer destroy_retained_checker(&checker)
		universe, _ := artifact_scope(artifact, 0, .Universe)
		pkg, _ := artifact_scope(artifact, universe, .Package)
		scope, _ := artifact_scope(artifact, pkg, .Procedure)
		if !testing.expect_value(t, retained_initialize_universe(checker, universe, target.windows_amd64(), {}), Error.None) {return}
		i8_type, _ := retained_typed_basic(artifact, .I8)
		if example.rhs == .Float_Runtime || example.rhs == .Float_Untyped {
			i8_type, _ = retained_typed_basic(artifact, .F32)
		}
		if example.rhs == .Wide_Value || example.rhs == .Wide_Runtime {i8_type, _ = retained_typed_basic(artifact, .U128)}
		if example.rhs == .Set_Constant || example.rhs == .Set_Runtime || example.rhs == .Set_Mismatch {
			element, _ := retained_typed_basic(artifact, .Int)
			backing, _ := retained_typed_basic(artifact, .U8)
			i8_type, _ = retained_range_bit_set(artifact, element, backing, 0, 7, target.windows_amd64())
		}
		if example.operator.kind == .Shift_Left_Assign && example.rhs == .Untyped {
			i8_type, _ = retained_typed_basic(artifact, .I128)
		}
		rhs_type, _ := retained_untyped_basic(artifact, .Integer)
		if example.rhs == .Mismatch {rhs_type, _ = retained_typed_basic(artifact, .I16)}
		if example.rhs == .Matching || example.rhs == .Runtime {rhs_type = i8_type}
		if example.rhs == .Float_Runtime {rhs_type = i8_type}
		if example.rhs == .Wide_Value || example.rhs == .Wide_Runtime {rhs_type = i8_type}
		if example.rhs == .Set_Constant || example.rhs == .Set_Runtime {rhs_type = i8_type}
		if example.rhs == .Set_Mismatch {rhs_type, _ = retained_typed_basic(artifact, .I16)}
		if example.rhs == .Unsigned_Runtime {rhs_type, _ = retained_typed_basic(artifact, .U8)}
		x, _ := artifact_symbol(artifact, "x", scope, .Variable, i8_type, false, {})
		if !testing.expect_value(t, retained_register_lexical_operand(checker, x, .Variable), Error.None) {return}
		data := (^Retained_Checker_Data)(checker)
		if example.rhs == .Wide_Value {
			_, add_error := retained_universe_add(data, "y", .Variable, {mode = .Value, type = rhs_type})
			if !testing.expect_value(t, add_error, Error.None) {return}
		} else if example.rhs == .Runtime || example.rhs == .Unsigned_Runtime || example.rhs == .Float_Runtime || example.rhs == .Wide_Runtime || example.rhs == .Set_Runtime {
			y, y_error := artifact_symbol(artifact, "y", scope, .Variable, rhs_type, false, {})
			if !testing.expect_value(t, y_error, Error.None) ||
			   !testing.expect_value(t, retained_register_lexical_operand(checker, y, .Variable), Error.None) {return}
		} else {
			exact, exact_error := retained_store_exact(data, 0, exact_test_int(example.value))
			if !testing.expect_value(t, exact_error, Error.None) {return}
			_, add_error := retained_universe_add(data, "y", .Constant, {mode = .Constant, type = rhs_type, exact = exact})
			if !testing.expect_value(t, add_error, Error.None) {return}
		}
		messages: [2]diagnostic.Message
		message_text: [128]u8
		sink := Retained_Diagnostic_Sink{messages = messages[:], text = message_text[:]}
		input := Retained_Check_Input{
			checker = checker, tree = tree, scope = scope, node = left_id, snapshot = snapshot,
			description = target.windows_amd64(), scratch = context.allocator, diagnostics = &sink,
			options = {integer_division_by_zero = example.zero_policy},
		}
		report: Uncovered_Report
		left, left_error := check_retained_expression(input, &report)
		if !testing.expect_value(t, left_error, Error.None) {return}
		input.node = assignment
		result, right, error := retained_compound_binary(input, &report, left, left_id, right_id, operator)
		if !testing.expect_value(t, error, example.error) {return}
		if error != .None {continue}
		shift := example.operator.kind == .Shift_Left_Assign || example.operator.kind == .Shift_Right_Assign
		runtime_rhs := example.rhs == .Runtime || example.rhs == .Unsigned_Runtime ||
		               example.rhs == .Float_Runtime || example.rhs == .Wide_Value || example.rhs == .Wide_Runtime || example.rhs == .Set_Runtime
		expected_mode := Addressing_Mode.Variable if runtime_rhs else Addressing_Mode.Constant
		if example.rhs == .Wide_Value {expected_mode = .Value}
		testing.expect_value(t, right.mode, expected_mode)
		if shift {
			expected_type := rhs_type
			if !runtime_rhs && example.message == "" {expected_type, _ = retained_typed_basic(artifact, .Uint)}
			equal, equal_error := types_equal(artifact, right.type, expected_type)
			testing.expect_value(t, equal_error, Error.None)
			testing.expect(t, equal)
		} else {
			testing.expect_value(t, right.type, i8_type)
		}
		testing.expect_value(t, right.provenance, syntax.Node_Ref{right_id, nodes[6 + tag_count].span})
		if shift && example.message != "" {
			testing.expect_value(t, result.provenance, syntax.Node_Ref{assignment, nodes[1 + tag_count].span})
		} else {
			testing.expect_value(t, result.provenance, syntax.Node_Ref{})
		}
		if !runtime_rhs {
			formatted_text: [32]u8
			formatted, format_error := retained_exact_format(checker, right.exact, 10, formatted_text[:], context.allocator)
			testing.expect_value(t, format_error, Error.None)
			testing.expect_value(t, formatted, example.value)
		}
		if example.message != "" {
			testing.expect_value(t, result.mode, Addressing_Mode.Invalid)
			if testing.expect_value(t, sink.message_count, 1) {
				testing.expect_value(t, messages[0].message, example.message)
				testing.expect_value(t, messages[0].primary, nodes[6 + tag_count].span)
				testing.expect_value(t, messages[0].severity, diagnostic.Severity.Error)
				testing.expect_value(t, messages[0].code, "SEM009")
			}
			input.diagnostics = nil
			_, _, missing_sink := retained_compound_binary(input, &report, left, left_id, right_id, operator)
			testing.expect_value(t, missing_sink, Error.Uncovered_Construct)
		} else {
			testing.expect_value(t, sink.message_count, 0)
			testing.expect_value(t, result.mode, Addressing_Mode.Value)
			testing.expect_value(t, result.type, i8_type)
			if example.operator.kind == .Shift_Left_Assign && example.rhs == .Untyped {
				input.description = target.js_wasm32()
				_, _, wasm_error := retained_compound_binary(input, &report, left, left_id, right_id, operator)
				testing.expect_value(t, wasm_error, Error.Uncovered_Construct)
			}
			if example.operator.kind == .Multiply_Assign && example.rhs == .Wide_Value {
				input.description = target.js_wasm32()
				_, _, wasm_error := retained_compound_binary(input, &report, left, left_id, right_id, operator)
				testing.expect_value(t, wasm_error, Error.Uncovered_Construct)
			}
		}
	}
}
