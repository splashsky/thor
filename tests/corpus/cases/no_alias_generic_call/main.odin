package main
f :: proc(#no_alias p:^$T) { _ = p^ }
main :: proc(){ x:int; f(&x) }
