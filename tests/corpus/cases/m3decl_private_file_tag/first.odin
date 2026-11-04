#+private file
#+private package
package p

local :: 1
@(private="package")
shared :: 2
foreign {
	external :: proc() ---
}
when 1 == 1 {
	conditional :: 3
}
