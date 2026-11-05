package p
U :: (union {})
pair :: (proc "contextless" () -> ((U), (int)) {u: (U); return (u), (1)})
f :: (proc "contextless" () {_, n := (pair)(); _ = (n)})
