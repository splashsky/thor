package p

@(private="file")
FLAG :: true
when FLAG {
	Selected :: 1
} else {
	Selected :: Missing
}
#assert(Selected == 1)
