package main
f :: proc(b: bool) { defer (b) or_continue }
main :: proc() {}
