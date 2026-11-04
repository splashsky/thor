package m3stmt_switch_break_return

bare :: proc() -> int {
	switch {
	case: if 1 == 2 {break}; return 1
	}
}

wrapped :: proc() -> int {
	switch {
	case: if (1 == 2) {break}; return 1
	}
}

inner_loop :: proc() -> int {
	switch {
	case: for {break}; return 1
	}
}

inner_switch :: proc() -> int {
	switch {
	case: switch {case: break}; return 1
	}
}

main :: proc() {}
