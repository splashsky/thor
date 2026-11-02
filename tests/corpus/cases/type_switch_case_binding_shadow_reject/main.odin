package main
U :: union {int, string}
main :: proc() { u: U = 1; switch q in u { case int: q(1); q :: proc() {}; case string: _ = q } }
