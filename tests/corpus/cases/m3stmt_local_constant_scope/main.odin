package m3stmt_local_constant_scope

result :: proc() -> int {
	return 1
	after :: 3
}

main :: proc() {
	x := 1
	{
		if x {}
		x :: (1 == 1)
	}
	{
		if (x) {}
		x :: ((1 == 1))
	}
	_ = x
	first, second :: 1, 2
	forward :: later
	later :: 3
	_ = first
	_ = second
	_ = (forward)
	return
	last :: 4
}
