package main
f :: proc(b: int) { defer (b) or_continue }
main :: proc() {}
