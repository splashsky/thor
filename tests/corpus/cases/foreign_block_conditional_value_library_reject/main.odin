package main
foreign fake { x: int }
foreign { when FLAG { fake: int } }
FLAG :: true
main :: proc() { _ = x; _ = fake }
