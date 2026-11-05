package main

work :: (#force_inline proc "contextless" (x: $T, y: (Missing)) -> T where false { return x })
main :: proc() {}
