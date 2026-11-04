package p

CC :: type_of(ODIN_DEFAULT_CALLING_CONVENTION)
#assert(ODIN_DEFAULT_CALLING_CONVENTION == CC.Odin)
#assert(len(CC) == 14)
#assert(u8(CC.CDecl) == 3)
#assert(u8(CC.Win64) == 9)
