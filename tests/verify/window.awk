/^fn escapeWindow\(src: Bytes, i: Int\)/ {
    found=1
    print
    print "    requires { 0 <= i && i <= byte_len(src)"
    print "        && i <= 9223372036854775807 - 10 }"
    print "    proves { byte_len(result) <= 10"
    print "        && byte_len(result) <= byte_len(src) - i }"
    next
}
found { print }
found && /^}/ { exit }
END { if (!found) exit 1 }
