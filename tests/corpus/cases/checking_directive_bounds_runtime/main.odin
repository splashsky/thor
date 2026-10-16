package main
import "core:fmt"
events:int
index::proc()->int{events=events*10+1;return 1}
main::proc(){a:=[2]int{3,7};#no_bounds_check x:=a[index()];#bounds_check {x+=a[index()]};fmt.println(x,events)}
