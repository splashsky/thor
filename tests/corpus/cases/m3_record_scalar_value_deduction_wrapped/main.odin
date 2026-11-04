package main

B :: struct(V: bool) {x: int}
F :: struct(V: f32) {x: int}
S :: struct(V: string) {x: int}
fb :: (proc(x: ($T/(B)(($V)))) {#assert((V)); _ = (x)})
ff :: (proc(x: ($T/(F)(($V)))) {#assert((V) == (1.5)); _ = (x)})
fs :: (proc(x: ($T/(S)(($V)))) {#assert((V) == ("ok")); _ = (x)})
main :: proc() {a: (B)((true)); b: (F)((1.5)); c: (S)(("ok")); (fb)((a)); (ff)((b)); (fs)((c))}
