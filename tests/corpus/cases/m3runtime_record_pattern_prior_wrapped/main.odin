package p
Box :: (struct(T: typeid) {value:(T)})
Arr :: (struct(N: (int)) {data:[(N)](int)})
types :: (proc(a:($T), b:(^Box((T)))) {})
values :: (proc($N:(int), a:(^Arr((N)))) {})
