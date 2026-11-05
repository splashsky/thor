package p

main :: proc() {
	x := (7)
	_ = (x)
	{
		x := ((x))
		_ = (x)
		{
			_ = (limit)
			limit :: (3)
			_ = (limit)
		}
		_ = (x)
	}
	when (true) {chosen := (x)}
	_ = (chosen)
	for i in ((0)..<(2)) {
		inner: for {
			_ = (i)
			break inner
		}
		_ = (i)
	}
}
