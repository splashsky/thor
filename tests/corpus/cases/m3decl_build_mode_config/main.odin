package p

when #config(EXPECT_OBJECT, false) {
	#assert(ODIN_BUILD_MODE == .Object)
	#assert((ODIN_BUILD_MODE == .Object))
} else {
	#assert(ODIN_BUILD_MODE == .Executable)
	#assert((ODIN_BUILD_MODE == .Executable))
}
