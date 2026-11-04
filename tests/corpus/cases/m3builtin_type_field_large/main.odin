package main

import "base:intrinsics"

Large :: struct {
	a, b, c, d, e, f, g, h, i, j, k, l, m, n, o, p, q: int,
}

Missing :: intrinsics.type_field_type(Large, "missing")

main :: proc() {}
