package main

E :: (enum {A, B})
f :: (proc "contextless"(x: ($T)) {#partial switch (x) {case (.A):}})
main :: proc() {(f)((E.A))}
