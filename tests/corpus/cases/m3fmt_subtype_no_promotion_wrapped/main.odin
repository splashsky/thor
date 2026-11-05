package main
Base :: (struct { value: (int) })
Derived :: (struct { #subtype base: (Base) })
test :: proc(p: ^(Derived)) { _ = (p).value }
