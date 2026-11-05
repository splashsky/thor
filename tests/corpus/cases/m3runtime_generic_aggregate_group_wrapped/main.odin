package p

a :: (proc(#no_alias v: (^($D/([dynamic]($T)))), #any_int i: (int), loc := (#caller_location)) {})
b :: (proc(v: (^($D/([dynamic; ($N)]($T)))), i: (int), loc := (#caller_location)) {})
c :: (proc(#no_alias v: (^($D/(#soa([dynamic]($T))))), i: (int), loc := (#caller_location)) {})
g :: (proc{a, b, c})
