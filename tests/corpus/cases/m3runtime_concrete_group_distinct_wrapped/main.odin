package p

p :: (proc(ptr: (rawptr), a := (context.allocator)) {})
q :: (proc(ptr: (^int), a := (context.allocator)) {})
g :: (proc{p, q})
