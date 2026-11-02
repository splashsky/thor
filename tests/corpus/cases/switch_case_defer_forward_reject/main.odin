package main
main :: proc() { defer { switch 1 { case 1: q(1); q :: proc() {} } } }
