package m3stmt_anonymous_literal_bodies

main :: proc() {
	_ = proc() { _ = 1 }
	_ = (proc() {})
	_ = proc() { _ = proc() {} }
}
