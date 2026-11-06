package p

a :: (proc "contextless" (x: ([]($T/(u8))), y: (T)) -> (int) { return (1) })
b :: (proc "contextless" (x: ($U), y: ($V)) -> (bool) { return (true) })
g :: (proc{a, b})
f :: proc "contextless" (x: ([]u8), y: (u8)) -> (int) { return (g)((x), (y)) }
