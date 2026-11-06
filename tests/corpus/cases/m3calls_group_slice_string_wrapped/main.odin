package p

a :: (proc "contextless" (dst, src: ($T/([]($E)))) -> (int) { return (1) })
b :: (proc "contextless" (dst: ($T/([]($E/(u8)))), src: ($S/(string))) -> (int) { return (2) })
g :: (proc{a, b})
f :: proc "contextless" (dst, src: ([]u8)) -> (int) { return (g)((dst), (src)) }
h :: proc "contextless" (dst: ([]u8), src: (string)) -> (int) { return (g)((dst), (src)) }
j :: proc "contextless" (dst: ([]u8)) -> (int) { return (g)((dst), ("x")) }
a2 :: (proc "contextless" (dst: ($T/([]($E))), src: (T)) -> (int) { return (1) })
g2 :: (proc{a2, b})
h2 :: proc "contextless" (dst: ([]u8), src: (string)) -> (int) { return (g2)((dst), (src)) }
