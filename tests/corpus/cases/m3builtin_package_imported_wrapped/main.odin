package p

import "base:intrinsics"
import nickname "./sub"

#assert((intrinsics.is_package_imported(("p"))))
#assert((intrinsics.is_package_imported(("runtime"))))
#assert((intrinsics.is_package_imported(("actual_name"))))
#assert(!(intrinsics.is_package_imported(("nickname"))))
#assert(!(intrinsics.is_package_imported(("sub"))))
#assert(!(intrinsics.is_package_imported(("intrinsics"))))
#assert(!(intrinsics.is_package_imported(("missing"))))
#assert(!(intrinsics.is_package_imported(string16(("p")))))
_ :: nickname.Foo
