package m3stmt_named_result_shadow

probe :: proc() -> (value: int) {
	value := 1
	return
}

main :: proc() {}
