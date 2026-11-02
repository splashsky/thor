package main
U :: union {int, string}
main :: proc() { u: U = 1; switch x in u { case int: q(1); q :: proc() {}; _ = x; case string: _ = x } }
