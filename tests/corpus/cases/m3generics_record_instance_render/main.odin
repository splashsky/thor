package main

Maybe :: union(T: typeid) {T}
Pair :: struct(T, U: typeid) {a: T, b: U}
main :: proc() {m: Maybe(int); p: Pair(int, string); p = m; q: Box(Pair(int, string)); q = m; c: Count(3); c = m}
Box :: struct(T: typeid) {value: T}
Count :: struct($N: int) {value: [N]int}
