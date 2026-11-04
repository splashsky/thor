package main

first :: proc(args: ..int, tail: []int = nil) {}
second :: proc(args: []int, tail: ..int) {}

#assert(type_of(first) == type_of(second))

main :: proc() {}
