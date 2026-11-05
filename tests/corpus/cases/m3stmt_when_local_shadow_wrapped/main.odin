package p

main :: proc() {
	flag :: (true)
	{
		flag := (false)
		when (flag) {_ = (1)}
		_ = (flag)
	}
}
