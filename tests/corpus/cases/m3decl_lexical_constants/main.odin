package p

x :: 9

main :: proc() {
	x :: y
	y :: 42
	typed: i8 : 1
	{
		x :: 11
		y :: 77
		_ = x
		_ = y
		_ = typed
	}
	_ = x
}
