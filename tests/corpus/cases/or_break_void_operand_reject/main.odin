package main
f :: proc() {}
main :: proc() { _ = f() or_break MissingLabel }
