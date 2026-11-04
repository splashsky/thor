package m3stmt_when_inactive_local

main :: proc() {
	when 1 == 2 {
		x := 1
	}
	_ = x
}
