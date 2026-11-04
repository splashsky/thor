package p

@(private="file")
FLAG :: false
when !FLAG {
	Other :: 2
} else {
	Other :: Missing
}
#assert(Other == 2)
