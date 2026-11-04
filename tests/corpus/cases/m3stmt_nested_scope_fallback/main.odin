package m3stmt_nested_scope_fallback

value :: 1

main :: proc() {
	value := 2
	inside :: proc() { _ = value }
	inside()
	_ = value
}
