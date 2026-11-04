package m3stmt_generic_body_type_error_wrapped

f :: proc(x: ($T)) -> (T) {
	y := x == x
	return (y)
}

main :: proc() {
	_ = f(1)
}
