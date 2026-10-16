package main
import "core:fmt"
main::proc(){a:=[3]int{2,4,6};code:=0;#unroll for x,i in a {code=code*10+x+i};fmt.println(code)}
