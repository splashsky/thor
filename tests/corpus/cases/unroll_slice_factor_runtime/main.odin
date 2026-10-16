package main
import "core:fmt"
main::proc(){a:=[]int{1,2,3,4,5};sum:=0;#unroll(2) for x in a {sum+=x};fmt.println(sum)}
