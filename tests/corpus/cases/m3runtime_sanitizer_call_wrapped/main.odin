package p

@(no_sanitize_address, no_sanitize_memory, no_sanitize_thread)
a :: (proc "contextless" (n: (int)) -> int { return (n) })
b :: (proc "contextless" (n: (uint)) -> uint { return (n) })
g :: (proc{a, b})
f :: proc "contextless" (n: (int)) -> (int, int) { return (a)((n)), (g)((n)) }
