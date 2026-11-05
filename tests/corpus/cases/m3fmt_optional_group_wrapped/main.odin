package main
a :: proc(n: (int)) -> ((int), (bool)) #optional_ok { return (n), (true) }
b :: proc(s: (string)) -> (int) { return len((s)) }
g :: (proc{a, b})
main :: proc() {}
