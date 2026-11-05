package main
a :: proc(n: (int)) -> ((int), (bool)) #optional_ok { return (n), (true) }
b :: proc(n: (int)) -> (int) { return (n) }
g :: (proc{a, b})
main :: proc() {}
