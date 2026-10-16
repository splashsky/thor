package driver

import "../syntax"
import "core:testing"

@(test)
procedure_groups_keep_operator_entries_and_raw_provenance :: proc(t: ^testing.T) {
	p: Expression_Pipeline
	defer destroy_expression_pipeline(&p)
	if !expression_pipeline(t, "proc{f, pkg.g}", &p) {return}
	testing.expect(t, !p.result.has_errors)
	testing.expect_value(t, p.result.region_count, 0)
	groups := 0
	for node, i in p.nodes[:p.result.node_count] {
		if node.kind != .Procedure_Group {continue}
		groups += 1
		wrapper := syntax.Node_ID(i + 1)
		child, _ := syntax.first_child(p.tree, wrapper)
		for kind in ([?]syntax.Kind{.Operator, .Identifier_Expression, .Selector_Expression}) {
			child_node, _ := syntax.node(p.tree, child)
			testing.expect_value(t, child_node.kind, kind)
			if kind == .Operator {
				token, token_error := syntax.token(p.tree, child_node.tokens.start)
				if !testing.expect_value(t, token_error, syntax.Error.None) {return}
				testing.expect_value(t, p.raw[int(token.origin)].span, child_node.span)
			}
			child, _ = syntax.next_sibling(p.tree, child)
		}
		testing.expect_value(t, child, syntax.Node_ID(0))
	}
	testing.expect_value(t, groups, 1)
}
