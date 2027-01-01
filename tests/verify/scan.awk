BEGIN {
    print "module LawDialects"
    print "export first"
}
/^fn first\(b: Bytes, i: Int, limit: Int\)/ {
    found = 1
    print
    print "    requires { 0 <= i && i <= limit && limit <= byte_len(b) }"
    print "    proves { i <= result && result <= limit }"
    next
}
found { print }
found && /^}/ { exit }
END { if (!found) exit 1 }
