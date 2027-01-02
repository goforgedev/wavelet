"""Exercise implicit let closure through the installed LawSpec command."""
from pathlib import Path
import re
import shutil
import subprocess
import sys
import tempfile


CANONICAL = '''unit example.letlayout

law "|Nested checks| is
  definition:
    for all (flag :: Bool) =>
      let
        saved = flag
        inverse = not saved
      in
        -- An end let comment is data.
        if saved then
          let actual = not inverse in
            actual = flag
          end let
        else
          inverse
        end if
      end let
    end for all
  end definition
end law

-- A sibling law follows the dedent.
law "|Quoted words| is
  definition:
    let label = "end let" in
      label = "end let"
    end let
  end definition
end law

law "|Last check| is
  definition:
    let held = true in
      -- The final body closes two lets at EOF.
      let again = held in
        again
      end let
    end let
  end definition
end law

end unit
'''

# Keep a real pre-dedent projection independent of the current converter.
EXPLICIT = '''spec example.letlayout:

  property "Nested checks":
    check:
      forall (flag :: Bool):
        let
          saved = flag
          inverse = not saved
        in
          # An end let comment is data.
          if saved then
            let actual = not inverse in
              actual == flag
            end let
          else
            inverse
          end if
        end let
  # A sibling law follows the dedent.

  property "Quoted words":
    check:
      let label = "end let" in
        label == "end let"
      end let

  property "Last check":
    check:
      let held = True in
        # The final body closes two lets at EOF.
        let again = held in
          again
        end let
      end let
'''


def check_layout(text):
    assert text.count('# An end let comment is data.') == 1, text
    assert text.count('# A sibling law follows the dedent.') == 1, text
    assert text.count('# The final body closes two lets at EOF.') == 1, text
    assert text.count('"end let"') == 2, text
    code = re.sub(r'"[^"\n]*"|#[^\n]*', '', text)
    assert not re.search(r'\bend\s+let\b', code), text
    assert len(re.findall(r'\blet\b', code)) == 5, text
    assert text.count('  property "') == 3, text
    assert 'actual == flag' in text, text


def main():
    wvl = Path(shutil.which(sys.argv[1])).absolute()
    with tempfile.TemporaryDirectory() as work:
        root = Path(work)

        def run(*args, fails=False):
            p = subprocess.run([wvl, 'spec', *args], cwd=root,
                               text=True, capture_output=True)
            report = p.stdout + p.stderr
            if p.returncode not in ((1, 2) if fails else (0,)):
                raise AssertionError((args, p.returncode, report))
            return report

        source = root / 'nested.lawspec'
        source.write_text(CANONICAL)
        run('fmt', source)
        original = source.read_bytes()
        run('convert', source, '--to', 'py', '-o', 'projected')
        assert source.read_bytes() == original
        shown = root / 'projected/nested.py.lawspec'
        expected = shown.read_bytes()
        check_layout(shown.read_text())

        previous = root / 'old.py.lawspec'
        previous.write_text(EXPLICIT)
        run('fmt', previous)
        assert previous.read_bytes() == expected, previous.read_text()
        for path in (shown, previous):
            run('fmt', '--check', path)
            run('fmt', path)
            run('fmt', path)
            assert path.read_bytes() == expected, path.read_text()

        run('convert', shown, '--to', 'canonical', '-o', 'restored')
        restored = root / 'restored/nested.lawspec'
        assert restored.read_bytes() == original, restored.read_text()
        run('convert', restored, '--to', 'py', '-o', 'again')
        assert (root / 'again/nested.py.lawspec').read_bytes() == expected

        args = ('--engine', 'standalone', '--count', '32')
        for path in (shown, restored):
            report = run('test', path, *args)
            assert '3 laws, 1 quantified' in report and 'passed' in report, report
        assert shown.read_bytes() == expected
        false = root / 'false.py.lawspec'
        changed = shown.read_text().replace('actual == flag', 'actual != flag', 1)
        false.write_text(changed)
        report = run('test', false, *args, fails=True)
        assert 'failed law Nested checks' in report, report
        block = """spec layout.breaks:

  property "Bind values":
    check:
      let
        saved = True
        inverse = not saved
      in
        saved and not inverse
"""
        probe = root / 'block.py.lawspec'
        probe.write_text(block)
        run('check', probe)
        for broken in (
            block.replace('        saved and', '      saved and'),
            block.replace('      in\n', ''),
            block.replace('        inverse =', '    inverse ='),
            block.replace('        saved and not inverse\n', ''),
        ):
            assert broken != block
            probe.write_text(broken)
            report = run('check', probe, fails=True)
            assert 'invalid or incomplete LawSpec view' in report, report
            assert probe.read_text() == broken
        print('Python let dedent, old spelling, round trip and mutation passed')


if __name__ == '__main__':
    main()
