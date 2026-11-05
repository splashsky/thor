package main
f :: proc(b: int) { defer (b) or_break }
main :: proc() {}
