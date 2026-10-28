package main
f :: proc(#no_alias p:^int){ p^ = 3 }
main :: proc(){ x:int; f(&x) }
