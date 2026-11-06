package main

R :: (struct { value: (matrix[(2), (2)](f32)) })
f :: (proc(x: ^(R), a: (string)) {})
g :: (proc(x: ^(R), b: (int)) {})
G :: (proc{f, g})
main :: proc() {}
