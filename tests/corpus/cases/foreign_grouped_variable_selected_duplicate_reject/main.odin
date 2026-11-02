package main
foreign { when true { x, y: int }; y: bool }
main :: proc() { _ = x; _ = y }
