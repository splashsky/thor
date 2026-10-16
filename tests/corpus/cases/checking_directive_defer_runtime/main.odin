package main
import "core:fmt"
main::proc(){x:=0;defer fmt.println(x);#no_bounds_check defer x+=3;#bounds_check {x=4};fmt.println(x)}
