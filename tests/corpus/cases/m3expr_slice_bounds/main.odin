package main

limit :: 5
one :: 1

main :: proc() {
	array: [3]int
	slice: []int
	first := array[5:4]
	second := array[4:1]
	third := slice[2:1]
	fourth := "xyz"[5:4]
	fifth := array[limit:one]
	sixth := array[(limit):(one)]
	_, _, _, _, _, _ = first, second, third, fourth, fifth, sixth
}
