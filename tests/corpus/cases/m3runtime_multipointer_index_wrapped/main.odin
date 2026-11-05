package p
f :: (proc "contextless" (p: ([^](int)), i: (int)) -> (int) {((p)[(i)]) = (1); return ((p)[(i)])})
g :: (proc "contextless" (p: (^([^](int)))) -> (int) {return ((p)[(0)])})
