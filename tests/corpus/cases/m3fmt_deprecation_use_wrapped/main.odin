package main
@(deprecated=(("use new"))) old :: (proc() {})
main :: proc() { (old)() }
