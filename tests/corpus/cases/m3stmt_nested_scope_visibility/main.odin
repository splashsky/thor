package m3stmt_nested_scope_visibility

main :: proc() {
	constant :: 42
	local := 1
	inside :: proc() { _ = constant; _ = local }
	inside()
	_ = local
}
