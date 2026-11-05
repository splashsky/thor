package p
S :: (struct {x: (int)})
f :: (proc "contextless" (p: (^(S))) {((p).x) /= (0)})
