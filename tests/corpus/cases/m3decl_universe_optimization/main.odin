package p

#assert(int(type_of(ODIN_OPTIMIZATION_MODE).None) == -1)
#assert(int(type_of(ODIN_OPTIMIZATION_MODE).Minimal) == 0)
#assert(int(type_of(ODIN_OPTIMIZATION_MODE).Size) == 1)
#assert(int(type_of(ODIN_OPTIMIZATION_MODE).Speed) == 2)
#assert(int(type_of(ODIN_OPTIMIZATION_MODE).Aggressive) == 3)
#assert(int(ODIN_OPTIMIZATION_MODE) == #config(EXPECT_OPTIMIZATION, 0))
