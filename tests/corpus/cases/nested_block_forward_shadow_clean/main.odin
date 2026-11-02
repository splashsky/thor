package main
main :: proc() { q :: proc() {}; { q(1); q :: proc(x: int) {} }; q() }
