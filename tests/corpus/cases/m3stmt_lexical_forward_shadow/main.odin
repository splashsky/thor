package m3stmt_lexical_forward_shadow

main :: proc() {
	x := 1
	{
		if x {}
		x :: true
	}
	{
		if (x) {}
		when true { x :: true }
	}
	_ = x
}
