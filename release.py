"""release.py - Nova's version number.

Usage: python3 release.py                 shows the current version
       python3 release.py patch|minor|major|X.Y.Z
           sets the new version everywhere, rebuilds every .tns under its new
           name (nova_llm_v1.2.0.tns), points the docs at the new names and dates
           the changelog's "Unreleased" notes. Needs: pip install pycryptodome

Version numbers are MAJOR.MINOR.PATCH:
  patch  fixes, nothing new for users           1.0.0 -> 1.0.1
  minor  new features, topics or commands       1.0.0 -> 1.1.0
  major  a big change, like a new kind of brain 1.0.0 -> 2.0.0
The number lives in VERSION and in each app as NOVA_VERSION, which the
"version" command shows on the calculator. llm/build_nova_llm.ps1 reads VERSION.
After a push to main, GitHub publishes release vX.Y.Z with the .tns files and the
changelog notes (.github/workflows/publish.yml).
"""
import datetime, os, re, sys
import lua2tns

HERE = os.path.dirname(os.path.abspath(__file__))
SEMVER = re.compile(r'^(\d+)\.(\d+)\.(\d+)$')
LINE = re.compile(r'^local NOVA_VERSION = "[^"]*"$', re.M)


def today():
    """Release date as Australia/Sydney sees it (the README's "Last updated" uses the same).
    NOVA_RELEASE_NOW=<ISO UTC time> fakes the clock for testing."""
    now = os.environ.get('NOVA_RELEASE_NOW')
    now = (datetime.datetime.fromisoformat(now).replace(tzinfo=datetime.timezone.utc) if now
           else datetime.datetime.now(datetime.timezone.utc))
    try:
        from zoneinfo import ZoneInfo
        return now.astimezone(ZoneInfo('Australia/Sydney')).date().isoformat()
    except Exception:
        print('warning: no Australia/Sydney time zone data; dating the release in UTC', file=sys.stderr)
        return now.date().isoformat()


def current():
    with open(os.path.join(HERE, 'VERSION')) as f:
        return f.read().strip()


DOCS = ('README.md', 'NOVA_LLM_GUIDE.md')


def next_version(old, arg):
    m = SEMVER.match(old)
    if not m:
        sys.exit('VERSION is not X.Y.Z: ' + old)
    a, b, c = map(int, m.groups())
    if arg == 'patch':
        return '%d.%d.%d' % (a, b, c + 1)
    if arg == 'minor':
        return '%d.%d.0' % (a, b + 1)
    if arg == 'major':
        return '%d.0.0' % (a + 1)
    n = SEMVER.match(arg)
    if not n:
        sys.exit('expected patch, minor, major or X.Y.Z, got ' + arg)
    if tuple(map(int, n.groups())) <= (a, b, c):
        sys.exit('%s is not newer than %s' % (arg, old))
    return arg


def main(argv):
    old = current()
    if len(argv) < 2:
        print(old)
        return
    new = next_version(old, argv[1])

    # the changelog needs notes to release
    path = os.path.join(HERE, 'CHANGELOG.md')
    with open(path, encoding='utf-8') as f:
        log = f.read()
    m = re.search(r'^## Unreleased\n(.*?)(?=^## )', log, re.M | re.S)
    if not m or not m.group(1).strip():
        sys.exit('CHANGELOG.md has no notes under "## Unreleased"; write what changed first')

    lua_files = lua2tns.shipped()
    for lua in lua_files:
        with open(lua, encoding='utf-8', newline='') as f:
            src = f.read()
        if len(LINE.findall(src)) != 1:
            sys.exit('no single NOVA_VERSION line in ' + os.path.relpath(lua, HERE))
        with open(lua, 'w', encoding='utf-8', newline='') as f:
            f.write(LINE.sub('local NOVA_VERSION = "%s"' % new, src))
    with open(os.path.join(HERE, 'VERSION'), 'w') as f:
        f.write(new + '\n')

    date = today()
    log = log.replace('## Unreleased\n', '## Unreleased\n\n## %s - %s\n' % (new, date), 1)
    with open(path, 'w', encoding='utf-8') as f:
        f.write(log)

    # the docs name each file with its version: point them at the new names
    for doc in DOCS:
        p = os.path.join(HERE, doc)
        with open(p, encoding='utf-8') as f:
            text = f.read()
        with open(p, 'w', encoding='utf-8') as f:
            text = text.replace('_v%s.tns' % old, '_v%s.tns' % new)
            if doc == 'README.md':
                text = re.sub(r'^Last updated: \d{4}-\d{2}-\d{2}$', 'Last updated: ' + date, text, flags=re.M)
            f.write(text)

    for lua in lua_files:
        out, _ = lua2tns.build(lua, new)
        print('built', os.path.relpath(out, HERE))
    print('%s -> %s: %d apps rebuilt' % (old, new, len(lua_files)))
    print('next: git add -A && git commit -m "Release %s" && git push   (GitHub then publishes release v%s)' % (new, new))


if __name__ == '__main__':
    main(sys.argv)
