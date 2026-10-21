package main
foo :: proc() -> context { return context }
main :: proc() { _ = foo() }
