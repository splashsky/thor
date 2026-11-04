package m3stmt_compound_integer

main :: proc() {
	x := 8
	y := 2
	x += y
	x -= y
	x *= y
	x /= y
	x %= y
	x %%= y
	x &= y
	x |= y
	x ~= y
	x &~= y
	_, _ = x, y
}
