package p

a :: (proc "contextless" (x: ($T)) -> (int) { return (1) })
b :: (proc "contextless" (x: ($T/([]($E)))) -> (bool) { return (true) })
g :: (proc{a, b})
f :: proc "contextless" (x: ([]u8)) -> (bool) { return (g)((x)) }
