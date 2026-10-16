package driver

import "../syntax"
import "../literal"
import "core:testing"

@(test)
call_policy_expressions_keep_policy_call_and_literal_ownership :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "#force_inline f(0x7)", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	policies := 0
	count := 0
	storage: [1][8]u8
	value: literal.Number
	for node, i in p.nodes[:p.result.node_count] {
		if node.kind == .Call_Policy_Expression {
			policies += 1
			wrapper := syntax.Node_ID(i + 1)
			child, _ := syntax.first_child(p.tree, wrapper)
			for kind in ([?]syntax.Kind{.Operator, .Name, .Call_Expression}) {
				child_node, _ := syntax.node(p.tree, child)
				testing.expect_value(t, child_node.kind, kind)
				if kind != .Call_Expression {
					token, token_error := syntax.token(p.tree, child_node.tokens.start)
					if !testing.expect_value(t, token_error, syntax.Error.None) {return}
					testing.expect_value(t, p.raw[int(token.origin)].span, child_node.span)
				}
				child, _ = syntax.next_sibling(p.tree, child)
			}
			testing.expect_value(t, child, syntax.Node_ID(0))
		}
		if node.kind != .Literal_Expression {continue}
		token, token_error := syntax.token(p.tree, node.tokens.start)
		if !testing.expect_value(t, token_error, syntax.Error.None) {return}
		decoded, error := literal.decode_number(p.snapshot, p.raw[int(token.origin)], storage[count][:])
		if !testing.expect_value(t, error, literal.Error.None) {return}
		testing.expect(t, !decoded.has_errors)
		value = decoded.number
		count += 1
	}
	testing.expect_value(t, policies, 1)
	testing.expect_value(t, count, 1)
	testing.expect_value(t, value.base, u8(16))
	testing.expect_value(t, value.digits[0], u8(7))
}
