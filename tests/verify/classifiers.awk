{ print }
/^fn cont\(x: Int\)/ {
    print "    proves { result == (x > 127 && x < 192) }"
}
/^fn blank\(b: Int\)/ {
    print "    proves { result == (b == 9 || b == 32) }"
}
/^fn digit\(b: Int\)/ {
    print "    proves { result == (b > 47 && b < 58) }"
}
/^fn alpha\(b: Int\)/ {
    print "    proves { result == (b == 95 || (b > 64 && b < 91)"
    print "        || (b > 96 && b < 123)) }"
}
/^fn punctuation\(b: Int\)/ {
    print "    proves { result == ((b > 32 && b < 35) || b == 37"
    print "        || (b > 39 && b < 46) || b == 47 || (b > 57 && b < 63)"
    print "        || (b > 90 && b < 94 && b != 92) || b == 123 || b == 125) }"
}
/^fn op_pair\(a: Int, b: Int\)/ {
    print "    proves { result == ((b == 62 && (a == 45 || a == 124))"
    print "        || (b == 61 && (a == 61 || a == 33 || a == 60 || a == 62))"
    print "        || (a == 38 && b == 38) || (a == 124 && b == 124)) }"
}
/^fn comment\(style: Int, a: Int, b: Int\)/ {
    print "    proves { result == ((a == 59 && style == 4)"
    print "        || (a == 45 && b == 45 && (style == 7 || style == 3))"
    print "        || (a == 35 && (style == 5 || style == 2))"
    print "        || (a == 47 && b == 47 && style == 1)"
    print "        || (a == 59 && style == 6)) }"
}
