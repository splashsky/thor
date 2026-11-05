package main

work :: (#force_inline proc "contextless" (ptr: $P/^$Field, $T: typeid, $name: string) -> ^T where false { return nil })
main :: proc() {}
