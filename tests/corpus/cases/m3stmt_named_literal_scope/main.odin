package m3stmt_named_literal_scope

main :: proc() {
	_ = later
	later :: proc() { _ = constant }
	constant :: 42
	other :: (proc() {})
	_ = other
}
