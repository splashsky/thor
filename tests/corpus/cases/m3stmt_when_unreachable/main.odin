package m3stmt_when_unreachable

main :: proc() {
	when 1 == 1 {
		return
		_ = 1
	}
}
