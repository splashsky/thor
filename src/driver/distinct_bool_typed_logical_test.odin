package driver

import "core:testing"

@(test)
distinct_boolean_typed_logical_preserves_left_type :: proc(t: ^testing.T) {
	cases := [?]string{
		"package main\nFlag :: distinct bool\nOther :: distinct bool\nmain :: proc() { x: Flag; y: Flag; z: Flag = x && y; _ = z }\n",
		"package main\nFlag :: distinct bool\nOther :: distinct bool\nmain :: proc() { x: Flag; y: Other; z: Flag = x && y; _ = z }\n",
		"package main\nFlag :: distinct bool\nOther :: distinct bool\nmain :: proc() { x: Flag; y: Other; z: Other = y || x; _ = z }\n",
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: bool; z: Flag = x && y; _ = z }\n",
		"package main\nFlag :: distinct bool\nmain :: proc() { x: Flag; y: bool; z: bool = y && x; _ = z }\n",
		"package main\nFlag :: distinct bool\nOther :: distinct bool\nmain :: proc() { x: Flag : true; y: Other : false; z: Flag = x && y; _ = z }\n",
		"package main\nFlag :: distinct bool\nOther :: distinct bool\nmain :: proc() { x: Flag : true; y: Other : false; z :: x || y; #assert(z); _ = z }\n",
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
distinct_boolean_typed_logical_rejects_wrong_result :: proc(t: ^testing.T) {
	c: check_case
	result, ok := check_source(t, &c, "package main\nFlag :: distinct bool\nOther :: distinct bool\nmain :: proc() { x: Flag; y: Other; z: Other = x && y; _ = z }\n")
	if !ok {return}
	testing.expect_value(t, result.error, Check_Error.None)
	testing.expect_value(t, result.diagnostics, 1)
	if result.diagnostics == 1 {testing.expect_value(t, c.messages[0].message, "Cannot assign value 'x && y' of type 'Flag' to 'Other' in a variable declaration")}
}
