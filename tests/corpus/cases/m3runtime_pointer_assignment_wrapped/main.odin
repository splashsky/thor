package p
S :: (struct {x: (int)})
f :: (proc "contextless" (a, b: (^(S))) {(a^) = (b^)})
g :: (proc "contextless" (p, q: (^(int))) {(p^), (q^) = (q^), (p^)})
