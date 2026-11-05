package main
f :: proc(x: ($T)) -> (T) { return (x) }
alias :: ((f) if (true) else (f))
main :: proc() {}
