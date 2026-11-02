package main
main :: proc() { if false { q(1); q :: proc() {} } else { _ = 1 } }
