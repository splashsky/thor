package main
f :: proc(#no_alias p := cast(^int)nil) {}
main :: proc(){f()}
