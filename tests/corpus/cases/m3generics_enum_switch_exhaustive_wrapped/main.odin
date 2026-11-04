package main

E :: (enum {A, B})
f :: (proc "contextless"(x: ($T)) {switch (x) {case (.A), (.B):}})
main :: proc() {(f)((E.A))}
