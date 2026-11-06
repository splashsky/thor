package main
N :: (struct {next: (^(N))})
a :: proc(n:(^(N))) {}
b :: proc(n:(^(N))) {}
g :: (proc{a,b})
main :: proc() {}
