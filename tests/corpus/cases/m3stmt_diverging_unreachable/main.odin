package m3stmt_diverging_unreachable

stop :: proc "contextless" () -> ! { for {} }

first :: proc() {
	stop()
	_ = 1
}

second :: proc() {
	(stop())
	_ = 2
}

third :: proc() {
	defer {
		stop()
		_ = 3
	}
}

main :: proc() {}
