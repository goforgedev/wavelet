"""Projection tests for standalone grammar. A source may have no runtime."""


def check(call, snapshot, tmp, views, suffix):
    def roundtrip(name, source):
        path = tmp / (name + '.lawspec')
        path.write_text(source)
        for d in views:
            folder = tmp / (name + '-' + d)
            call('convert', path, '--to', d, '-o', folder)
            shown = folder / (name + suffix(d))
            restored = tmp / ('restore-' + name + '-' + d)
            call('convert', shown, '--to', 'canonical', '-o', restored)
            assert snapshot(restored) == snapshot(tmp / (name + '-canonical')), d
        assert path.read_text() == source
        return path

    def malformed(source, changes):
        path = tmp / 'broken.lawspec'
        for old, new in changes:
            assert old in source
            broken = source.replace(old, new, 1)
            path.write_text(broken)
            out = tmp / 'rejected-view'
            call('convert', path, '--to', 'py', '-o', out, bad=True)
            assert path.read_text() == broken and not out.exists(), (old, new)

    def unsupported(path, key):
        out = tmp / 'unsupported.rs.wvl'
        for args in [('check', path), ('test', path, '--engine', 'standalone'),
                     ('generate', path, '--target', 'wavelet', '-o', out)]:
            result = call(*args, bad=True)
            assert key + ' declarations currently support conversion only' in result, result
            assert not out.exists()

    header = 'unit sample.service\n'
    trivial = 'law "|Control| is definition: true end definition end law\nend unit\n'
    resource = '''handle Store
resource Store is concurrent
  acquire is openStore () end acquire
  release store is closeStore store end release
  reset store is resetStore store end reset
end resource
'''
    suite = '''harness sample.tests for sample.service is
  strategy base :: Int32 is one of 0, 1, 2 end strategy
  strategy derived of type Integer is
    (bind n of type Integer from base in one of n + 2 end bind)
    such that it > 0
  end strategy
  share Store per unit
  order random
  parallel
  for law "|Control|
    use base for definition.input
    repeat 3
    retry flaky 2
    classify n = 1 as "middle"
    cover 100% "range" when n >= 0
    target maximize n
    witness (if allowed then 1 else 2 end if) for allowed.amount
    timeout 50 ms
  end for law
  for laws "|One|, "|Two|
    tags smoke
  end for laws
  benchmark `if  end and 雪` is false end benchmark
end harness
'''
    path = roundtrip('resource', header + resource + trivial)
    unsupported(path, 'resource')
    path = roundtrip('policies', header + suite + trivial)
    unsupported(path, 'harness')
    roundtrip('embedded', header + resource + suite + trivial)
    roundtrip('external', suite)
    for d in views:
        shown = tmp / ('policies-' + d) / ('policies' + suffix(d))
        assert '`if  end and 雪`' in shown.read_text()
        assert 'one of 0, 1, 2' in shown.read_text()
    malformed(header + resource + suite + trivial, [
        ('acquire is openStore ()', 'acquire is'),
        ('end acquire', 'end reset'),
        ('release store', 'release'),
        ('release store is closeStore store end release', ''),
        ('reset store is resetStore store', 'reset store is resetStore (store'),
        ('end resource', ''),
        ('sample.tests for sample.service', 'sample.tests'),
        ('base :: Int32', 'base ::'),
        ('one of 0, 1, 2', 'one of 0, 1,'),
        ('from base in', 'from in'),
        ('end bind)', 'end bind'),
        ('share Store per unit', 'share Store per each'),
        ('use base for definition.input', 'use base for definition.'),
        ('repeat 3', 'repeat 0'),
        ('retry flaky 2', 'retry 2'),
        ('100%', '101%'),
        ('target maximize n', 'target maximize'),
        ('classify n = 1 as', 'classify as'),
        ('timeout 50 ms', 'timeout 50 hours'),
        ('end for laws', 'end for law'),
        ('false end benchmark', 'end benchmark'),
        ('end harness', 'end unit'),
        ('order random', 'law forbidden is definition: true end definition end law')
    ])
    print('Standalone harness directives, dependent generators and resources passed')

    guards = '''unit sample.guards
type Empty is one of end type
function isPositive (x of type Integer) -> Bool is
  first matching case of x:
    when #any if it > 0 then true
    otherwise false
  end case
end function
laws for isPositive are
  partial because "only examples"
end laws
end unit
'''
    declarations = '''unit sample.effects
type Status is one of | Pass | Fail end type
ability Signal is
  current :: Bool
laws
  law "|Current| is definition: current = true end definition end law
end laws
end ability
handler flag for Signal with state b :: Bool start if true then true else false end if is
  operation current by ref.read end operation
end handler
handlers both is flag, other end handlers
function read (ignored :: Bool) -> Bool is
  handle current with flag end handle
end function
end unit
'''
    roundtrip('guards', guards)
    roundtrip('declarations', declarations)
    malformed(guards, [('if it > 0', 'if'), ('then true', 'true'),
                       ('partial because "only examples"', 'partial'),
                       ('end laws', 'end law')])
    malformed(declarations, [('by ref.read', 'by'), ('with flag end', 'with end'),
                             ('both is flag, other', 'both is flag,'),
                             ('start if true then', 'start if then'),
                             ('end laws', 'end law')])
    print('Guarded patterns, nested laws and handler boundaries passed')

    feature = '''unit sample.convert
mapping encode of type Bool -> Text is
  row true, "yes"
  otherwise "no"
end mapping
property responds (p) with (q) is
  whenever p, eventually q
end property
law "|Review| is
  definition: true end definition
  references:
    #S{ref law "|Review| definition, ref function eligible}
    ref function policy.refund
    ref law "|Review| references."|Policy|
    "|Policy|: "Approval"
  end references
end law
end unit
'''
    roundtrip('mappings', feature)
    malformed(feature, [('row true,', 'row true'), ('Bool -> Text', 'Bool ->'),
                        ('otherwise "no"', 'otherwise'), ('(q) is', '() is'),
                        ('whenever p, eventually q', 'whenever p,'),
                        ('ref function policy.refund', 'ref function policy.'),
                        ('ref function eligible}', 'ref function eligible,}'),
                        ('"|Policy|: "Approval"', '"|Policy|:')])
    quoted = '''unit sample.message
function body (ignored :: Bool) -> Text is
  """Opening "quoted" words
-- still text
end unit
"""
end function
law sample is definition: """""" must be "" end definition end law
end unit
'''
    roundtrip('quotes', quoted)
    malformed(quoted, [('"""\nend function', '"\nend function'),
                       ('"""""" must be', '""" must be')])
    print('Typed mappings, temporal clauses, references and triple strings passed')
    single = '''unit sample.triple
law "|Actual value| is
  definition:
    """an "example"
-- literal""" must be "an \\"example\\"\\n-- literal"
  end definition
end law
end unit
'''
    live = tmp / 'triple-value.lawspec'
    live.write_text(single)
    call('test', live, '--engine', 'standalone')
    live.write_text(single.replace('an "example"', 'changed'))
    call('test', live, '--engine', 'standalone', bad=True)
    live.write_text(single.replace('an "example"', 'an\\titem'))
    assert 'unsupported escape' in call('check', live, bad=True)

    steps = '''workflow submit :: Job -> Either _ Reply is
  stage :: Job -> Either Error Job
    retry exponential 100ms 2 3 max 1s jitter full when accepts
    timeout 200ms else TimedOut
    rateLimit tokenBucket 2 1s wait max 10ms
    circuitBreaker 2 100us cooldown 30us
    bulkhead 1 reject
    compensate undo
    hedge 50ms max 3
    cache 4611686018426999us
  all accumulate
    then left
    >>= right
  end all combine keepFirst
  >>= check
  <$> project
  ensure valid else invalid
  ?? fallbackValue
end workflow
'''
    whole = header + steps + trivial
    roundtrip('workflow', whole)
    inferred = tmp / 'inferred.lawspec'
    inferred.write_text(header + '''workflow submit :: Int32 -> Either _ Int32 is
  stage :: Int32 -> Either Text Int32
end workflow
''' + trivial)
    unsupported(inferred, 'workflow')
    for d in views:
        shown = tmp / ('workflow-' + d) / ('workflow' + suffix(d))
        for op in ('>>= right', '>>= check', '<$> project', '?? fallbackValue'):
            assert op in shown.read_text(), (d, op)
    malformed(whole, [
        ('stage :: Job -> Either Error Job', 'stage :: Job -> Either Error'),
        ('100ms 2 3', '100ms 2'), ('jitter full', 'jitter never'),
        ('timeout 200ms', 'timeout 2'), ('wait max 10ms', 'wait max'),
        ('cooldown 30us', 'cooldown'), ('bulkhead 1 reject', 'bulkhead 1'),
        ('compensate undo', 'compensate'), ('50ms max 3', '50ms max'),
        ('4611686018426999us', '4611686018427000us'),
        ('>>= right', '> >= right'), ('then left','then'), ('end all combine keepFirst','end all'),
        ('>>= check', '> >= check'), ('ensure valid else invalid','ensure valid'),
        ('?? fallbackValue','??'), ('end workflow','end model'),
        (steps, 'workflow a :: Job -> Job is timeout 15ms end workflow\n'),
    ])
    print('Workflows, parallel stages and bounded policy syntax passed')

    actor = '''actor counter :: Counter by Int64 is
  start create by 0
  on increment by successor when small
  on read by current
  restart from recover by load
end actor
'''
    supervisor = '''supervisor pool is
  rest for one
  at most 3 restarts in 5s
  permanent counter
  transient observer
end supervisor
'''
    protocol = '''protocol Report is
  send Maybe (List Int64) . receive Unit
  ! Int64 . ? Text .
end protocol
protocol Closed is end protocol
'''
    scenario = '''scenario `reply and receipt` in counter is
  channel reply :: Report
  mailbox receipts of Int64
  par
    n <- increment 1
    send reply n
  with
    receive reply m or else
      read
    end or else
    expect m = 1
    notice "This message must remain a single command even when it crosses the physical width."
    notice "Second command"
  end par
end scenario
'''
    source = header + actor + supervisor + protocol + scenario + trivial
    unsupported(roundtrip('processes', source), 'actor')
    for name, section in [('supervisor', supervisor), ('protocol', protocol),
                          ('scenario', scenario)]:
        path = tmp / (name + '.lawspec')
        path.write_text(header + section + trivial)
        unsupported(path, name)
    for d in views:
        shown = tmp / ('processes-' + d) / ('processes' + suffix(d))
        restored = shown.read_text().replace('\\\n|', '')
        assert 'n <- increment 1' in restored
        commands = [line.strip() for line in restored.splitlines()
                    if line.strip().startswith('notice ')]
        assert len(commands) == 2, (d, commands)
        assert commands[0].endswith('crosses the physical width."')
        assert commands[1] == 'notice "Second command"'
    malformed(source, [
        ('counter :: Counter by', 'counter :: Counter'),
        ('on increment by successor', 'on increment successor'),
        ('on read by current', 'on read by'),
        ('restart from recover by load', 'restart from recover'),
        ('rest for one', 'rest for all'), ('3 restarts', 'several restarts'),
        ('in 5s', 'in 5'), ('transient observer', 'transient'),
        ('receive Unit', 'receive'), ('send Maybe (List Int64)', 'send Maybe'),
        ('! Int64 .', '! .'), ('end protocol', 'end scenario'),
        ('`reply and receipt`', 'unquoted'),
        ('channel reply :: Report', 'channel reply Report'),
        ('mailbox receipts of Int64', 'mailbox receipts'),
        ('n <- increment 1', 'n < - increment 1'),
        ('n <- increment 1', 'n <-'), ('send reply n', 'send reply'),
        ('receive reply m', 'receive reply'), ('or else', 'or'),
        ('end or else', 'end or'), ('expect m = 1', 'expect m ='),
        ('end par', 'end scenario'), ('end scenario', 'end par'),
    ])
    print('Actors, supervisors, sessions and scenario command boundaries passed')
