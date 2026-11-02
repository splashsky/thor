package main
foreign fake { x: int }
when true { foreign { fake: int } }
main :: proc() { _ = x; _ = fake }
