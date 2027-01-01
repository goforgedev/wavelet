/^fn escapeWindow\(src: Bytes, i: Int\)/ {
    found=1
    print
    edge = (strict ? "<" : "<=")
    first = (strict ? " && byte_at(src, i) == 92" : "")
    progress = (strict ? " && 1 <= byte_len(result)" : "")
    print "    requires { 0 <= i && i " edge " byte_len(src)"
    print "        && i <= 9223372036854775807 - 10" first " }"
    print "    proves { byte_len(result) <= 10"
    print "        && byte_len(result) <= byte_len(src) - i" progress " }"
    next
}
found { print }
found && /^}/ { exit }
END { if (!found) exit 1 }
