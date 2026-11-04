package p

when ODIN_OS == .Windows {
	Selected :: 1
} else {
	Selected :: 2
}
#assert(Selected == 1)
