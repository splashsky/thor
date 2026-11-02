package main
main :: proc() { q :: proc() {}; a :: q; a(1) }
