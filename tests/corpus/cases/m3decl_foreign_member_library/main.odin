package p

foreign import lib "system:c"
foreign lib {
	x: int
	f :: proc() ---
}
