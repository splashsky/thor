package main
N :: (struct {next: (^(N)), value: (int)})
a :: proc(n:(^(N))) {}
b :: proc(n:(^(N)), value:(int)) {}
g :: (proc{a,b})
main :: proc() {}
