package m3stmt_local_multi_assignment

main :: proc() {
	x := 1
	y := 2
	x, y = y, x
	x, _ = 3, 4
	_, y = 5, 6
	x, x = 7, 8
	_, _ = x, y
	count := 1
	amount := 2.5
	count, amount = 3, 4.5
	_, _ = count, amount
}
