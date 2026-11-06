package p

A :: (enum {X})
f :: (proc "contextless" (x: ($T/(A))) {})
g :: proc "contextless" (x: (A)) { (f)((x)) }
