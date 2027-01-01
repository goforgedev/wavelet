package main

import (
	"github.com/qiniu/x/xgo/ng"
	"math/big"
)

func init() { suites["xgo_wide"] = func() { walkWide(xgoWide) } }

func xgoWide(a, x, b, y uint64) {
	u, v := ng.Uint128_Cast__c(a, x), ng.Uint128_Cast__c(b, y)
	p, q := ng.Int128_Cast__7(u), ng.Int128_Cast__7(v)
	wideFull("compareUnsigned", u.Cmp__1(v), a, x, b, y)
	wideFull("compareSigned", p.Cmp__1(q), a, x, b, y)
	both := func(op string, unsigned, signed *big.Int) {
		wideResidue(op, unsigned, a, x, b, y)
		wideResidue(op, signed, a, x, b, y)
	}
	both("add", u.XGo_Add__1(v).BigInt(), p.XGo_Add__1(q).BigInt())
	both("sub", u.XGo_Sub__1(v).BigInt(), p.XGo_Sub__1(q).BigInt())
	both("mul", u.XGo_Mul__1(v).BigInt(), p.XGo_Mul__1(q).BigInt())
}
