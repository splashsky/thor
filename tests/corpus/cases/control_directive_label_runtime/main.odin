package main
import "core:fmt"
E::enum{a,b}
main::proc(){a:=[3]int{1,2,3};x:=0;outer: #reverse for v in a {x=v;break outer};pick: #partial switch E.a {case .a:x+=4;break pick};fmt.println(x)}
