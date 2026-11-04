package m3stmt_duplicate_labels

main :: proc() {
	outer: for {}
	{
		outer: for {break outer}
	}
}
