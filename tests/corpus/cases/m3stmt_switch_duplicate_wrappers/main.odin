package m3stmt_switch_duplicate_wrappers

probe :: proc(x: int) {
	switch x {
	case 1:
	case 1:
	}
	switch (x) {
	case 1:
	case (1):
	}
}

main :: proc() {}
