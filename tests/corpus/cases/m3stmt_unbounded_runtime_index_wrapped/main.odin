package p

f :: proc "contextless" (p: ([^](int))) -> int {
	return ((p)[(-1)])
}

g :: proc "contextless" (p: (^[2]int)) -> int {
	#no_bounds_check return ((p)[(-1)])
}
