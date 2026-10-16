package main
import "core:fmt"
R::#row_major matrix[2,3]int
C::#column_major matrix[2,3]int
main::proc(){r:=R{1,2,3,4,5,6};c:=C{1,2,3,4,5,6};ra:=transmute([6]int) r;ca:=transmute([6]int) c;fmt.println(ra[1],ra[3],ca[1],ca[3])}
