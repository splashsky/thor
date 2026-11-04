package constants

when ODIN_OS == .Windows && ODIN_ARCH == .amd64 && ODIN_ENDIAN == .Little {
	chosen :: 1
} else {
	chosen :: 2
}

#assert(chosen == 1)
#assert(ODIN_OS != .Linux)
#assert(ODIN_ARCH != .arm64)
#assert(ODIN_ENDIAN != .Big)
#assert(int(ODIN_OS) == 1)
#assert(int(ODIN_ARCH) == 1)
#assert(int(ODIN_ENDIAN) == 0)
