package p
P :: (distinct (proc "contextless" ()))
E :: (enum {A, B})
S :: (bit_set[(E)])
R :: (struct {f: (P), p: (rawptr), e: (E), s: (S)})
work :: (proc "contextless" () {})
f :: (proc "contextless" (cb: (P)) -> (R) {return (R{(cb), (nil), (.A), (nil)})})
g :: (proc "contextless" () -> (R) {return (R{(work), (nil), (.A), (nil)})})
