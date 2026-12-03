#!/usr/bin/env python3
"""What CI checks, and what you can run yourself: python3 .github/check.py

In .github/ because KoLmafia installs scripts/, relay/, data/, images/, ccs/
and planting/ (ScriptManager.permissibles) and would copy a checker in any of
them into whoever's mafia folder.

The ASH checks are the point: a relay script that will not compile is served
as a one-byte 404, with the reason only in KoLmafia's own log, so a missing
function or a reserved word used as a name is invisible until the page comes
up blank. Everything below catches one of those on a diff instead.
"""

import re
import subprocess
import sys
from pathlib import Path

# Imports that come from another installed project. Empty on purpose: this
# page installs into a vanilla KoLmafia on its own, and check_dependencies
# below is what notices if that ever stops being true.
EXTERNAL_IMPORTS = set()

# Functions those imports provide, lower-cased: ASH identifiers are
# case-insensitive.
EXTERNAL_SYMBOLS = set()

# Where a bare `import <x.ash>` is looked for among the folders we ship.
# KoLmafiaCLI.findScriptFile also searches the mafia root, planting/, and both
# scripts/ and relay/ recursively.
# tests/ is here too, since that is where tests/*.ash import the page from in
# the repository, before dev-install.sh flattens them into scripts/.
IMPORT_DIRS = ("relay", "scripts", "tests")


def tracked():
    # Uncommitted files count, so a new file is not read as a missing one.
    out = subprocess.run(
        ["git", "ls-files", "--cached", "--others", "--exclude-standard"],
        capture_output=True, text=True, check=True
    ).stdout
    return sorted(p for p in out.split("\n") if p and Path(p).exists())


def read(path):
    return Path(path).read_text(errors="replace")


def node(args, **kwargs):
    # A contributor without node gets one line rather than a traceback.
    try:
        return subprocess.run(["node", *args], capture_output=True, text=True, **kwargs)
    except FileNotFoundError:
        return None


# ---- imports and symbols ----

# What a line can start with that makes it a statement rather than a definition.
STATEMENTS = {
    "if", "while", "foreach", "for", "switch", "case", "return", "repeat",
    "until", "else", "elseif", "try", "finally", "catch", "do", "in", "by",
    "remove", "new", "exit", "break", "continue", "sort", "default", "typedef",
    "static", "and", "or", "not", "delete", "print",
}

# Type tokens, which may start a definition and are never called.
TYPES = {
    "void", "boolean", "int", "float", "string", "buffer", "matcher", "item",
    "effect", "skill", "familiar", "location", "monster", "slot", "element",
    "class", "stat", "phylum", "coinmaster", "thrall", "servant", "vykea",
    "path", "bounty", "modifier", "record", "aggregate",
}

# One type token, optional aggregate brackets, the name, the paren.
DEF = re.compile(
    r"^\s*([A-Za-z_][A-Za-z0-9_]*)(?:\s*\[[^\]]*\])?\s+([a-zA-Z_][a-zA-Z0-9_]*)\s*\(",
    re.M,
)
# A dot is allowed before the name: ASH's method syntax, `page.hbValue()`, is
# how most of this repository calls itself. is_ours() filters the builtins it
# lets through.
CALL = re.compile(r"(?<![A-Za-z0-9_$])(?<!new )([a-zA-Z_][a-zA-Z0-9_]*)\s*\(")
RECORD = re.compile(r"^\s*record\s+([a-zA-Z_][a-zA-Z0-9_]*)", re.M)
# Both spellings KoLmafia accepts, bare or with a folder.
IMPORT = re.compile(r'import\s+[<"]([^>"]+)[>"]')


def import_targets(name):
    if "/" in name:
        return [name]
    return [f"{d}/{name}" for d in IMPORT_DIRS]


def external_imports(files):
    found = set()
    for f in files:
        if f.endswith((".ash", ".js")):
            found |= {m.group(1) for m in IMPORT.finditer(read(f))} & EXTERNAL_IMPORTS
    return found


def check_imports(files, fail, shipped):
    # An unresolved import aborts the script at load.
    for f in files:
        if not f.endswith((".ash", ".js")):
            continue
        for m in IMPORT.finditer(read(f)):
            name = m.group(1)
            if name in EXTERNAL_IMPORTS:
                continue
            if not any(t in shipped for t in import_targets(name)):
                fail(f, f"import {name} resolves to nothing we ship")


def ash_strip(text):
    # Comments and string literals, so a name written in either is not read as
    # code. ASH has no block comment and takes both quotes. Comments go first,
    # or an apostrophe in prose pairs with the next one in the file.
    text = re.sub(r"//[^\n]*", "", text)
    text = re.sub(r'"(?:[^"\\\n]|\\.)*"', '""', text)
    return re.sub(r"'(?:[^'\\\n]|\\.)*'", "''", text)


def ash_defines(text):
    found = set()
    for m in DEF.finditer(text):
        if m.group(1).lower() in STATEMENTS:
            continue
        found.add(m.group(2).lower())
    # A record is a type, and `new hb_demon(...)` reads as a call to it.
    found |= {m.group(1).lower() for m in RECORD.finditer(text)}
    return found - STATEMENTS - TYPES


def check_ash_symbols(files, fail, shipped):
    # A relay script that will not compile is served as a one-byte 404.
    ash = sorted(f for f in files if f.endswith(".ash"))
    raw = {f: read(f) for f in ash}
    text = {f: ash_strip(raw[f]) for f in ash}
    defines = {f: ash_defines(text[f]) for f in ash}

    # Ours, by the name: ASH's own library is lower_snake_case. Being defined
    # somewhere is not the test, since a deleted function is defined nowhere
    # and that is the case to catch.
    ours = set()
    for names in defines.values():
        ours |= names

    def is_ours(raw_name):
        return raw_name != raw_name.lower() or raw_name.lower() in ours

    by_name = {}
    for f in ash:
        for d in defines[f]:
            by_name.setdefault(d, set()).add(f)

    def reachable(start):
        # The raw source: `import "relay/x.ash"` is itself a string literal.
        seen, queue = {start}, [start]
        while queue:
            f = queue.pop()
            for m in IMPORT.finditer(raw.get(f, "")):
                for cand in import_targets(m.group(1)):
                    if cand in shipped and cand not in seen:
                        seen.add(cand)
                        queue.append(cand)
        return seen

    for f in ash:
        have = set()
        for g in reachable(f):
            have |= defines.get(g, set())
        called = {}
        for m in CALL.finditer(text[f]):
            called.setdefault(m.group(1).lower(), m.group(1))
        for name in sorted(called):
            if name in STATEMENTS or name in TYPES or name in have:
                continue
            if name in EXTERNAL_SYMBOLS or not is_ours(called[name]):
                continue
            where = by_name.get(name)
            detail = (f"defined only in {', '.join(sorted(where))} -- not imported here"
                      if where else "is not defined anywhere in this repository")
            fail(f, f"calls {called[name]}(), which {detail}")


# ---- reserved words ----

# Parser.reservedWords, in full.
RESERVED = {
    "aggregate", "boolean", "bounty", "break", "buffer", "by", "case",
    "catch", "class", "coinmaster", "contains", "continue", "default",
    "downto", "effect", "element", "else", "exit", "false", "familiar",
    "finally", "float", "for", "foreach", "from", "if", "in", "int",
    "item", "location", "matcher", "modifier", "monster", "new", "path",
    "phylum", "record", "remove", "repeat", "return", "rng", "servant",
    "skill", "slot", "stat", "static", "string", "switch", "thrall",
    "true", "try", "typedef", "until", "upto", "var", "void", "vykea",
    "while",
}

# A declaration or a parameter: a type, a name, and the thing that ends it.
DECL = re.compile(
    r"\b([A-Za-z_][A-Za-z0-9_]*)(\s*\[[^\]]*\])?\s+([A-Za-z_][A-Za-z0-9_]*)\s*(?=[;=,)])"
)

# A record body and a $type[...] literal read as declarations and are not.
# Parser.parseRecord does not check a field name against reservedWords.
RECORD_BODY = re.compile(r"\brecord\s+[A-Za-z_][A-Za-z0-9_]*\s*\{[^}]*\}", re.S)
PLURAL = re.compile(r"\$[A-Za-z_][A-Za-z0-9_]*\s*\[[^\]]*\]", re.S)


def ash_mask(text):
    # A placeholder, not spaces: blanking to nothing leaves the surrounding
    # tokens adjacent and DECL matches across the gap.
    def mask(m):
        return "0" + "\n" * m.group(0).count("\n")

    return PLURAL.sub(mask, RECORD_BODY.sub(mask, text))


def check_ash_reserved(files, fail):
    # A reserved word as a variable name does not compile, and a name that
    # cannot exist is never called, so no other check here sees it.
    for f in files:
        if not f.endswith(".ash"):
            continue
        text = ash_mask(ash_strip(read(f)))
        for n, line in enumerate(text.split("\n"), 1):
            for m in DECL.finditer(line):
                name = m.group(3)
                if name.lower() not in RESERVED:
                    continue
                # Reserved in the TYPE position is ordinary code: `int round`
                # is a declaration, `string from` is not.
                if m.group(1).lower() in RESERVED and m.group(1).lower() not in TYPES:
                    continue
                fail(f"{f}:{n}",
                     f"`{name}` is a reserved word and cannot be a variable"
                     f" or parameter name (Parser.reservedWords)")


# ---- the library this needs ----

# KoLmafia installs what dependencies.txt names when the project is checked
# out. ScriptManager.installDependencies splits each line on whitespace and
# skips it in silence when the first field is empty, so a line that begins with
# a space installs nothing and says nothing; relay/choice.ash then never
# arrives and the override is served as a one-byte 404.
DEPENDENCIES = "dependencies.txt"
DEP_LINE = re.compile(r"^(?:github\s+\S+/\S+(?:\s+\S+)*|\S+://\S+(?:\s+\S+)?)$")


def check_dependencies(files, fail):
    wanted = external_imports(files)
    if not wanted:
        return
    if DEPENDENCIES not in files:
        fail(DEPENDENCIES,
             f"is missing, but {', '.join(sorted(wanted))} comes from another project")
        return
    named = 0
    for n, line in enumerate(read(DEPENDENCIES).split("\n"), 1):
        if not line.strip() or line.strip().startswith("#"):
            continue
        named += 1
        if line != line.lstrip():
            fail(f"{DEPENDENCIES}:{n}",
                 "begins with whitespace, which KoLmafia skips without a word")
        elif not DEP_LINE.match(line.rstrip()):
            fail(f"{DEPENDENCIES}:{n}",
                 f"{line.strip()!r} is neither a url nor `github owner/repo`")
    if not named:
        fail(DEPENDENCIES, "names no project")


# ---- the page's script ----


def check_js_syntax(files, fail):
    for f in files:
        if not f.endswith(".js"):
            continue
        done = node(["--check", f])
        if done is None:
            fail(f, "needs node to parse this")
        elif done.returncode != 0:
            fail(f, done.stderr.strip().split("\n")[0])


def check_js_tests(files, fail):
    # The page's own checks. Run from here rather than as a second CI step so
    # that `python3 .github/check.py` locally is exactly what CI does.
    for f in sorted(f for f in files if f.endswith(".test.js")):
        done = node([f])
        if done is None:
            fail(f, "needs node to run this")
        elif done.returncode != 0:
            said = [l for l in (done.stdout + done.stderr).strip().split("\n") if l]
            fail(f, "fails: " + (said[-1] if said else "no output"))


# ---- the buffer trap ----

# `x.replace_string(a, b).to_int()` answers 0, with no error anywhere. ASH hands back a
# buffer when replace_string's result is used directly, and to_int of a buffer is 0 -- so a
# page of counts reads as a page of zeroes and nothing says why. Written as plain calls,
# to_int(replace_string(...)) does the same thing, so it is the buffer and not the chain.
# The fix is a string in between: either a variable, or .to_string().
CHAINED = re.compile(
    r"replace_string\s*\([^;]*?\)\s*\.\s*to_(?:int|float)\s*\("
    r"|to_(?:int|float)\s*\(\s*replace_string\s*\("
)


def check_ash_buffer_trap(files, fail):
    for f in files:
        if not f.endswith(".ash"):
            continue
        for n, line in enumerate(ash_strip(read(f)).split("\n"), 1):
            if CHAINED.search(line):
                fail(f"{f}:{n}",
                     "to_int/to_float reads replace_string's answer as a buffer and gives 0;"
                     " put a string in between (.to_string(), or a variable)")


# ---- the facts ----

# The quality ticks. Each key has to exist in three places at once -- the
# switch in ccb_data.ash that assigns it to a row, the tick in the page that
# hides it, and the rule in the stylesheet that colours it -- so a quality
# added to one and not the others is a tick that hides nothing, or a row with
# no colour. tests/ccb.test.js checks the same agreement from the other side;
# this is here so CI still fails on it when node is missing.
QUALITY_SOURCES = {
    "relay/ccb_data.ash": re.compile(r'return "([a-z]+)";'),
    "relay/relay_Consumption_Baby.ash": re.compile(r'keys\[\d+\] = "([a-z]+)";'),
    # The trailing guard matters: without it `.ccb-hide-drippyX` still reads
    # as the drippy rule and a renamed class passes.
    "relay/ccb.css": re.compile(r"\.ccb-hide-([a-z]+)(?![A-Za-z0-9_-])"),
}


def check_quality_keys(files, fail):
    found = {}
    for path, pattern in QUALITY_SOURCES.items():
        if path not in files:
            fail(path, "is not here")
            return
        found[path] = set(pattern.findall(read(path)))
        # An empty side would make every comparison below pass for nothing.
        if not found[path]:
            fail(path, "names no quality at all, so this check has no teeth")
            return
    every = set().union(*found.values())
    for path, keys in found.items():
        for missing in sorted(every - keys):
            fail(path, f"never mentions the {missing!r} quality, which the"
                       f" other two do")


# The fixture is a made-up record in showconsumption.php's shape, and it stays
# made up: a real page would put one account's lifetime history in the git
# history, and its pwd field would be a live credential there. This catches the
# second of those outright, and is the reason the fixture is written by hand
# rather than saved from the game.
FIXTURE = "testdata/showconsumption.html"
HASH = re.compile(r"\b(?!0{32}\b)[0-9a-f]{32}\b")


def check_fixture_scrubbed(files, fail):
    if FIXTURE not in files:
        fail(FIXTURE, "is not here, so tests/ccb_data.test.ash has nothing to read")
        return
    text = read(FIXTURE)
    for m in HASH.finditer(text):
        fail(FIXTURE, f"carries {m.group(0)[:8]}..., which has the shape of a"
                      f" session hash; blank it to zeros")
        break
    if "consumed the following" not in text:
        fail(FIXTURE, "does not look like showconsumption.php")


def main():
    files = tracked()
    shipped = set(files)
    problems = []

    def fail(where, what):
        problems.append(f"{where}: {what}")

    check_imports(files, fail, shipped)
    check_ash_symbols(files, fail, shipped)
    check_ash_reserved(files, fail)
    check_ash_buffer_trap(files, fail)
    check_js_syntax(files, fail)
    check_dependencies(files, fail)
    check_quality_keys(files, fail)
    check_fixture_scrubbed(files, fail)
    check_js_tests(files, fail)

    if problems:
        print(f"{len(problems)} problem(s):", file=sys.stderr)
        for p in problems:
            print(f"  {p}", file=sys.stderr)
        return 1

    ash = sum(1 for f in files if f.endswith(".ash"))
    tests = sum(1 for f in files if f.endswith(".test.js"))
    print(f"ok: imports, ash symbols and reserved words check out across {ash}"
          f" ash files; no to_int reads a buffer; the quality keys agree in all three places; the fixture"
          f" carries no session hash; {tests} node test file(s) passed")
    return 0


if __name__ == "__main__":
    sys.exit(main())
