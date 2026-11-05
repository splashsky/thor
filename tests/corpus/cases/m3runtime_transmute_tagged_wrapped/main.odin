#+no-instrumentation
package p
f :: (proc "contextless" (id: (typeid)) {_ = (transmute((u64))(id))})
