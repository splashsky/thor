package m3stmt_when_local_scope

main :: proc() {
	when 1 == 2 {
		x := 1
	} else {
		x := 2
	}
	_ = x
	when 1 == 1 {
		when 1 == 1 {
			y := 3
		}
	}
	_ = y
}
