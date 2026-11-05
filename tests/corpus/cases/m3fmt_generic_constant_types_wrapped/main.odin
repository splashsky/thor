package main

Kind :: (enum {First, Second})
Alias :: (Kind)
choose :: proc($kind: (Alias)) where (kind == .First) {}
sized :: proc($kind: (Kind), values: ([(kind)](int))) {}
array :: proc($values: ([(2)][(2)](i32)), $kinds: ([(2)](Kind))) {}
main :: proc() {}
