package main

a :: (proc "contextless" (x: ($T/([]($E)))) -> (bool) {return (true)})
b :: (proc "contextless" (x: ($T/([]($E/(u8))))) -> (bool) {return (false)})
g :: (proc{a, b})
f :: proc "contextless" (x: ([]u8), n: (int)) -> (bool) {return (g)(((x)[(n):]))}
main :: proc() {}
