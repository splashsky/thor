package p

a :: (proc(x: ($T), #no_broadcast y: (T)) {})
b :: (proc(x: ($U), y: (U)) {})
g :: (proc{a, b})
