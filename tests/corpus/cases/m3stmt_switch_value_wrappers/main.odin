package m3stmt_switch_value_wrappers

probe :: proc(x: int) {
	switch x {
	case 0, (1): _ = x
	case 2: _ = x
	case:
	}
	switch (x) {
	case (0), 1: _ = x
	case (2): _ = x
	case:
	}
	switch x {
	case x:
	case x:
	}
	switch (x) {
	case (x):
	case x:
	}
	switch {
	case 1 == 1: _ = x
	case (1 == 2): _ = x
	case:
	}
	switch {
	case (1 == 1): _ = x
	case 1 == 2: _ = x
	case:
	}
}

main :: proc() {}
