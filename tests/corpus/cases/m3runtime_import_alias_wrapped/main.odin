package p

import "base:intrinsics"
Alias :: ((intrinsics))
Next :: (Alias)
_ :: (Next)
Value :: (Next.type_is_integer((int)))
ok :: #assert((Value))
