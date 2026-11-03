package p

value :: #config(FEATURE, 0)
negative :: #config(NEGATIVE, 0)
#assert(value == 18446744073709551616)
#assert(negative == -18446744073709551616)
