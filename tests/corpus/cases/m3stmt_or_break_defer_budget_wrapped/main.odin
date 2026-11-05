package main
f :: proc(b: bool) { defer (b) or_break }
main :: proc() {}
