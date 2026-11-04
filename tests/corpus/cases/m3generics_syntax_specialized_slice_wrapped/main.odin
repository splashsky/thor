package main

V :: distinct []int
f :: (proc(a: ($T/([]($E)))) -> T {v: E; _ = v; return a})
main :: proc() {a: V; b: V = f((a)); _ = b}
