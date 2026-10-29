package main
main :: proc() { f :: proc() { x: int = B; _ = x }; B :: true; f() }
