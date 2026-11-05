package main
import "dep"
local :: proc(x: int) {}
outer :: (proc{dep.inner, dep.two, local})
main :: proc() {(outer)((1)); (outer)((f32(1)))}
