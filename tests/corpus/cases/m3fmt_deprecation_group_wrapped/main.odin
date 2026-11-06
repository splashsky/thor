package main
@(deprecated=(("use new"))) old :: (proc(x: (int)) {})
new :: (proc(x: (string)) {})
g :: (proc{old, new})
main :: proc() { (g)((1)) }
