package p

p :: (proc(ptr: (rawptr), a := (context.allocator)) {})
q :: (proc(ptr: (rawptr), a := (context.allocator)) {})
g :: (proc{p, q})
