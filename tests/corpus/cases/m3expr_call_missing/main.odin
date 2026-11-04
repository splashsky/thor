package main

f :: proc "contextless"(value: int, other: int) {}
main :: proc() { f() }
