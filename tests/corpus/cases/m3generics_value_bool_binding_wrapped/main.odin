package main
f :: proc($B: (bool)) -> bool {return B}
main :: proc() {_ = (f)((true)); _ = (f)((false))}
