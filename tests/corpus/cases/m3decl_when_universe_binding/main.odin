package main
when ODIN_OS == .Windows && ODIN_ARCH == .amd64 {
	Selected :: 1
} else {
	Selected :: 2
}
when #config(FEATURE, true) {
	Bare_Config :: true
}
when (#config((FEATURE), (true))) {
	Wrapped_Config :: true
}
main :: proc() {
	#assert(Selected == 1)
	#assert(Bare_Config && Wrapped_Config)
}
