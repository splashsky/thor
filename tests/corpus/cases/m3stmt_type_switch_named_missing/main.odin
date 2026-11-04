package p

A :: distinct int
Alias :: A

check :: proc(x: union {int, Alias, ^Alias}) {
	switch v in (x) {
	case int: _ = v
	}
}

main :: proc() {}
