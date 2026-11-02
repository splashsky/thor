package main
p :: proc() {}
main :: proc() { q :: p; r :: (q); r() }
