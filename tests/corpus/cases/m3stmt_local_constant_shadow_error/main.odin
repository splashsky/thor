package m3stmt_local_constant_shadow_error

main :: proc() {
	x := (1 == 1)
	{
		if (x) {}
		x :: 3
	}
	_ = x
}
