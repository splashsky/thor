#+feature using-stmt
package main
S::struct{x:int}
main::proc(){@() using s:=S{1};_=s}
