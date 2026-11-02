package main
p :: proc() {}
main :: proc() { q :: p; @(private = missing) a :: q; a() }
