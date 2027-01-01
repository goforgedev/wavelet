import {DatabaseSync} from 'node:sqlite'

const db = new DatabaseSync(process.argv[2])
db.exec('CREATE TABLE items (group_id TEXT, position INTEGER, name TEXT, amount TEXT, featured TEXT, PRIMARY KEY(group_id,position))')
const insert = db.prepare('INSERT INTO items VALUES (?,?,?,?,?)')
const add = (group, rows) => rows.forEach((row, i) => insert.run(group, i, ...row))
const first = ['文 🐢 <tag>', '+9223372036854775807', 'True']
add('all', [first, ['', '0', '0'], [null, null, null], ['null', '-9223372036854775808', '1']])
add('single', [['A "quote"', null, 'false']])
add('invalid', [first, ['oops','9223372036854775808', '1']])
add('malformed', [first, ['oops','23','maybe']])
add('long', [first, ['🐢'.repeat(1024), '3', 'T']])
add('too-many', Array(5).fill(first))
insert.close()
db.close()
