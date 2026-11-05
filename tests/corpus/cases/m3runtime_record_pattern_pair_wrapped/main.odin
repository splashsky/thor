package p
Pair :: (struct(K, V: typeid) {key: (K), value: (V)})
use_pair :: (proc(x: ([]((Pair)(($K), ($V))))) {})
use :: (proc() {p: [1](Pair((int), (bool))); (use_pair)((p[:]))})
