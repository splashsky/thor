package p

main :: proc() {
	x := 1
	{x := x + 1; _ = x}
	{x := true; _ = x}
	_ = x + 1
}
