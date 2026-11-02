package main
p :: proc() {}
main :: proc() { @(private) a :: p; a() }
