package constants

when FLAG {
	a :: later
	when CHECK {
		c :: 42
	} else {
		c :: 3
	}
	later :: 4
	CHECK :: true
} else {
	a :: 2
}

when false {
	b :: 1
} else when FLAG {
	b :: 5
} else {
	b :: 3
}

FLAG :: true
#assert(a == 4)
#assert(b == 5)
#assert(c == 42)
