package p

a :: (proc(x: ($T), #no_broadcast args: ..(T), loc := (#caller_location)) {})
b :: (proc(x: ($U), args: ([](int)), loc := (#caller_location)) {})
g :: (proc{a, b})
