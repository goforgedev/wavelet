// Serialized storage boundary for one local broker. The per-subscription
// workers mirror committed rows, in sequence order, over ordered IPC.
module.exports = function localStore(directory, topology, reviewed) {
  const {DatabaseSync} = require('node:sqlite')
  const {createHash} = require('node:crypto')
  const path = require('node:path')
  const filename = path.join(directory,'queues.sqlite')
  const topologyKey = JSON.stringify([topology.stack,
    Object.keys(topology.topics).sort(),Object.entries(topology.links).sort()])
  const fresh = !fs.existsSync(directory)
  if(reviewed && fresh!==(reviewed.before===null))
    throw Error('queue state changed after review')
  if(fresh) {
    fs.mkdirSync(directory,{mode:0o700})
    fs.closeSync(fs.openSync(filename,'wx',0o600))
  } else if(!fs.lstatSync(directory).isDirectory() ||
            !fs.lstatSync(filename).isFile()) {
    throw Error('expected a local queue state directory')
  }
  const db = new DatabaseSync(filename)
  function atomic(fn) {
    db.exec('BEGIN EXCLUSIVE')
    try {
      const result = fn()
      db.exec('COMMIT')
      return result
    } catch (err) {
      if(db.isTransaction)db.exec('ROLLBACK')
      throw err
    }
  }
  try {
    // Keep this local rollback-journal connection exclusive between commits.
    db.exec('PRAGMA locking_mode=EXCLUSIVE; PRAGMA synchronous=FULL; PRAGMA trusted_schema=OFF')
    atomic(()=>{
      if(fresh) {
        db.exec(`
          CREATE TABLE stack (schema_version INTEGER, topology TEXT) STRICT;
          CREATE TABLE pending (seq INTEGER PRIMARY KEY, name TEXT NOT NULL,
            body BLOB NOT NULL CHECK(length(body)<=65536)) STRICT;
          CREATE INDEX by_subscriber ON pending(name,seq);
          CREATE TABLE sent (seq INTEGER PRIMARY KEY, topic TEXT NOT NULL,
            request TEXT NOT NULL, digest TEXT NOT NULL, UNIQUE(topic,request)) STRICT;
        `)
        db.prepare('INSERT INTO stack VALUES (1,?)').run(topologyKey)
      }
      const rows=db.prepare('SELECT * FROM stack LIMIT 2').all()
      if(rows.length!==1 || rows[0].schema_version!==1 ||
         rows[0].topology!==(reviewed && !fresh?reviewed.before:topologyKey))throw Error('queue state topology mismatch')
      for(const {name,n} of db.prepare(
        'SELECT name,count(*) n FROM pending GROUP BY name').all())
        if(!Object.hasOwn(topology.links,name)||n>64)
          throw Error('invalid saved subscription')
    })
    const load=db.prepare('SELECT body FROM pending WHERE name=? ORDER BY seq')
    const take=db.prepare('DELETE FROM pending WHERE seq=(SELECT min(seq) FROM pending WHERE name=?)')
    const save=db.prepare('INSERT INTO pending (name,body) VALUES (?,?)')
    const find=db.prepare('SELECT digest FROM sent WHERE topic=? AND request=?')
    const log=db.prepare('INSERT INTO sent (topic,request,digest) VALUES (?,?,?)')
    const trim=db.prepare('DELETE FROM sent WHERE seq <= (SELECT seq FROM sent ORDER BY seq DESC LIMIT 1 OFFSET 4096)')
    return {
      // Hold the exclusive connection across worker startup. Preserve
      // the prior topology if worker launch, bind or grant creation fails.
      activate() {
        if(!reviewed)return
        atomic(()=>{
          if(reviewed.replay) {
            const prior=db.prepare('SELECT body FROM reviewed_plan WHERE id=1')
            if(prior.get()?.body!==reviewed.raw)
              throw Error('plan receipt changed after review')
            return
          }
          if(!fresh && reviewed.before!==topologyKey) {
            const update=db.prepare('UPDATE stack SET topology=? WHERE topology=?')
            if(update.run(topologyKey,reviewed.before).changes!==1)
              throw Error('queue state changed after review')
          }
          db.exec('CREATE TABLE IF NOT EXISTS reviewed_plan (id INTEGER PRIMARY KEY, body TEXT NOT NULL) STRICT')
          db.prepare('INSERT OR REPLACE INTO reviewed_plan VALUES (1,?)').run(reviewed.raw)
        })
      },
      restore: name => load.all(name).map(row=>Buffer.from(row.body)),
      remove(name) {
        if(take.run(name).changes!==1)throw Error('subscription state mismatch')
      },
      publish(topic, targets, bytes, key, full) {
        const hash=key && createHash('sha256').update(bytes).digest('hex')
        const prior=key && find.get(topic,key)
        if(prior)return prior.digest===hash?202:409
        if(full)return 429
        return atomic(()=>{
          if(key) {
            log.run(topic,key,hash)
            trim.run()
          }
          for(const w of targets)save.run(w.name,bytes)
          return 0
        })
      },
      close: ()=>db.close()
    }
  } catch(err) {
    db.close()
    throw err
  }
}
