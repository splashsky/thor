package p
P :: (distinct ([^](int)))
f :: (proc "contextless" (p: (P), lo: (int)) -> (P) {return ((p)[(lo):])})
g :: (proc "contextless" (p: (P), lo, hi: (int)) -> ([](int)) {return ((p)[(lo):(hi)])})
h :: (proc "contextless" (p: (^(P))) -> (P) {return ((p)[:])})
