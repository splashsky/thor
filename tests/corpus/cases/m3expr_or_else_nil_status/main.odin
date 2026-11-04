package main

E :: enum {None, Fail}
error_value: int

pointer_result :: proc "contextless" (fail: bool) -> (int, ^int) {
	if fail {return 7, &error_value}
	return 7, nil
}

enum_result :: proc "contextless" (fail: bool) -> (int, E) {
	if fail {return 7, .Fail}
	return 7, .None
}

main :: proc() {
	assert((pointer_result(false) or_else 42) == 7)
	assert(((pointer_result(true)) or_else (42)) == 42)
	assert((enum_result(false) or_else 42) == 7)
	assert(((enum_result(true)) or_else (42)) == 42)
}
