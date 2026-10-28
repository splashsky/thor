package main
a :: proc(x:^int){}
b :: proc(x:^bool){}
f :: proc{a,b}
main :: proc(){f(y = nil)}
