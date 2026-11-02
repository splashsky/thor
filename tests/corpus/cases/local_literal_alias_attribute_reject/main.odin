package main
main :: proc() { q :: proc() {}; @(private) a :: q; a() }
