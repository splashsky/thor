package main
main :: proc() { f :: proc() { x: bool = N; _ = x }; N :: 1; f() }
