package main
import "core:fmt"
main::proc(){a:=[3]int{1,2,3};code:=0;#reverse for x,i in a {code=code*10+x;_=i};fmt.println(code)}
