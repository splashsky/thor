package p

f :: (#force_no_inline (proc "contextless" (x: int) -> int { return x }))
g :: proc "contextless" (x: int) -> int { return (#force_inline (f)((x))) }
