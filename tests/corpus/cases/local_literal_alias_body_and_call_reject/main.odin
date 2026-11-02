package main
main :: proc() { q :: proc() { _ = missing }; a :: q; a(1) }
