#+no-instrumentation
package p
f :: (proc "contextless" () { (#assert((true))) })
