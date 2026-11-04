package m3stmt_nested_constant_capture

main :: proc() {
	answer :: 42
	_ = proc() { _ = answer }
	_ = proc() { _ = proc() { _ = answer } }
}
