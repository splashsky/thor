package p

#assert(size_of(ODIN_SANITIZER_FLAGS) == 4)
#assert((.Address in ODIN_SANITIZER_FLAGS) == #config(EXPECT_ADDRESS, false))
#assert((.Memory in ODIN_SANITIZER_FLAGS) == #config(EXPECT_MEMORY, false))
#assert((.Thread in ODIN_SANITIZER_FLAGS) == #config(EXPECT_THREAD, false))
