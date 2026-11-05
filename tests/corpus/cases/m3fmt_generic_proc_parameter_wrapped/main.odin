package main

search :: proc(array: ($A/([]($T))), callback: (proc((T)) -> (bool))) -> (index: (int), found: (bool)) {return}
identity :: proc(array: ([]($T)), callback: (proc(x: (T)) -> (T))) {}
shadow :: proc(array: ([]($T)), callback: (proc(T: (int)) -> (bool))) {}
concrete :: proc(array: ([]($T)), callback: (proc((int)) -> (bool))) {}
main :: proc() {}
