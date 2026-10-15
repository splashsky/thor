package main

main :: proc() {
	switch 1 {
	case 1:
		local := union {!}
		_ = local
	case: return
	}
}
