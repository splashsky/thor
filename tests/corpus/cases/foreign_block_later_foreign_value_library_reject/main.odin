package main
foreign fake { x: int }
foreign { fake: int }
main :: proc() { _ = x; _ = fake }
