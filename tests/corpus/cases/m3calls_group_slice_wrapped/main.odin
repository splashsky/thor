package p

a :: (#force_inline (proc "contextless" (x: ($T/([]($E)))) -> (int) { return (1) }))
b :: (#force_no_inline (proc "contextless" (x: ($T/([]($E/(u8))))) -> (int) { return (2) }))
g :: (proc{a, b})
f :: proc "contextless" (x: ([]u16)) -> int { return (g)((x)) }
