package m3stmt_incomplete_scope_shadow

when true {
	flag :: 2
}

probe :: proc() {
	flag := 1
	_ = flag
}

main :: proc() {}
