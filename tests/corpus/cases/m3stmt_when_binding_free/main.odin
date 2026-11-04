package m3stmt_when_binding_free

main :: proc() {
	when 1 == 1 {
		_ = 1
	} else {
		_ = 2
	}
	when 1 == 2 {
		_ = 3
	} else when 1 == 1 {
		_ = 4
	}
}
