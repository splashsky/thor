package main

f :: proc "contextless"(value: int, other: int) {}
main :: proc() { f(); g(); (g)(); h() }
g :: proc "contextless"(value: bool) {}
h :: proc "contextless"(value: ^int) {}
