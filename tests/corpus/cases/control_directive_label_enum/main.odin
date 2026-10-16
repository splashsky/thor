package main
E::enum{a,b}
main::proc(){outer: #partial switch E.a {case .a:break outer}}
