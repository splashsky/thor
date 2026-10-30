package driver

import "core:testing"

@(test)
distinct_boolean_compares_with_untyped_literal :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = x == true }\n",
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = false != x }\n",
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag : true; _ = x == false }\n",
	}
	for text in cases {
		c: check_case
		result, ok := check_source(t, &c, text)
		if !ok {continue}
		testing.expect_value(t, result.error, Check_Error.None)
		testing.expect_value(t, result.diagnostics, 0)
	}
}

@(test)
distinct_boolean_ordered_literal_rejected :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; _ = x < true }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, "Cannot compare expression. Operator '<' not defined between the types 'Flag' and 'Flag'.")}
}
