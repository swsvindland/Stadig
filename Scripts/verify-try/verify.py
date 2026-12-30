"""What an empty cache asks for that Android/gradle/verification-metadata.xml has no checksum for. Only for the branch verify-try.yml is on.

  verify.py added <committed.xml> <written.xml> <out.json>    what Gradle added to the file, and what it would change in it
  verify.py failed <gradle's log> <gradle home> <out.json>    what a build with the file as it is was stopped by; adds to <out.json>
  verify.py into <file.xml> <in.json>                         puts them into the file of this try, so that a build can go on past them
  verify.py table <committed.xml> <merged.xml> <in.json…>     all of them, each beside the checksum its server publishes, and the file with them
"""

import hashlib
import json
import os
import re
import sys
import time
import urllib.error
import urllib.request
import xml.etree.ElementTree as ElementTree

SPACE = "{https://schema.gradle.org/dependency-verification}"
# In the order settings.gradle.kts asks them.
SERVERS = [
    ("Google Maven", "https://dl.google.com/dl/android/maven2/"),
    ("Maven Central", "https://repo.maven.apache.org/maven2/"),
    ("Gradle Plugin Portal", "https://plugins.gradle.org/m2/"),
]


def checksums(path):
    """{(group, name, version, file): {sha256, …}}"""
    found = {}
    for component in ElementTree.parse(path).getroot().iter(SPACE + "component"):
        where = tuple(component.get(key) for key in ("group", "name", "version"))
        for artifact in component.iter(SPACE + "artifact"):
            values = {entry.get("value") for tag in ("sha256", "also-trust") for entry in artifact.iter(SPACE + tag)}
            found[where + (artifact.get("name"),)] = values
    return found


def added(committed, written, out):
    before, after = checksums(committed), checksums(written)
    new = [[*key, value] for key, values in sorted(after.items()) if key not in before for value in sorted(values)]
    changed = [[*key, sorted(before[key]), sorted(values)] for key, values in sorted(after.items()) if key in before and values != before[key]]
    json.dump({"new": new, "changed": changed}, open(out, "w"))
    print(f"{len(new)} new, {len(changed)} changed")


def failed(log, home, out):
    seen = json.load(open(out)) if os.path.exists(out) else {"new": [], "changed": []}
    names = set(re.findall(r"(\S+) \(([^():\s]+):([^():\s]+):([^():\s]+)\) from repository", open(log, errors="replace").read()))
    for file, group, name, version in sorted(names):
        folder = os.path.join(home, "caches/modules-2/files-2.1", group, name, version)
        copies = {
            hashlib.sha256(open(os.path.join(at, file), "rb").read()).hexdigest() for at, _, files in os.walk(folder) if file in files
        }
        for value in sorted(copies) or ["not in the cache"]:
            entry = [group, name, version, file, value]
            if entry not in seen["new"]:
                seen["new"].append(entry)
                print("  new:", f"{group}:{name}:{version}", file)
    json.dump(seen, open(out, "w"))


def get(url):
    """What's at [url], or None where there's nothing."""
    for wait in (5, 20, 60, None):
        try:
            with urllib.request.urlopen(url, timeout=60) as answer:
                return answer.read()
        except urllib.error.HTTPError as error:
            if error.code in (403, 404):
                return None
            if wait is None:
                raise
        except urllib.error.URLError:
            if wait is None:
                raise
        time.sleep(wait)


def published(group, name, version, file):
    """The server's name, the sha256 of its file, the kind of checksum it publishes beside it, and whether that one agrees."""
    for server, root in SERVERS:
        url = f"{root}{group.replace('.', '/')}/{name}/{version}/{file}"
        body = get(url)
        if body is None:
            continue
        for kind in ("sha256", "sha1"):
            beside = get(f"{url}.{kind}")
            if beside:
                words = beside.decode(errors="replace").split()
                return server, hashlib.sha256(body).hexdigest(), kind, bool(words) and words[0].lower() == hashlib.new(kind, body).hexdigest()
        return server, hashlib.sha256(body).hexdigest(), "none", False
    return "no server", "", "none", False


def merge(committed, entries):
    """The file's text with [entries], {(group, name, version, file): (sha256, origin)}, each where the file's own order has it."""
    lines = open(committed).read().split("\n")
    first = next(i for i, line in enumerate(lines) if line.strip() == "<components>") + 1
    last = next(i for i, line in enumerate(lines) if line.strip() == "</components>")
    components = {}
    at = first
    while at < last:
        head = re.match(r'\s*<component group="([^"]+)" name="([^"]+)" version="([^"]+)">', lines[at])
        end = next(i for i in range(at, last) if lines[i].strip() == "</component>")
        files, inside = {}, at + 1
        while inside < end:
            name = re.match(r'\s*<artifact name="([^"]+)">', lines[inside]).group(1)
            close = next(i for i in range(inside, end) if lines[i].strip() == "</artifact>")
            files[name] = lines[inside : close + 1]
            inside = close + 1
        components[head.groups()] = files
        at = end + 1
    order = list(components)
    if order != sorted(order):
        sys.exit("The file's components aren't in the order this script knows")
    for (group, name, version, file), (value, origin) in entries.items():
        files = components.setdefault((group, name, version), {})
        if file in files:
            sys.exit(f"{file} has a checksum already")
        files[file] = [
            f'         <artifact name="{file}">',
            f'            <sha256 value="{value}" origin="{origin}"/>',
            "         </artifact>",
        ]
    body = []
    for (group, name, version), files in sorted(components.items()):
        body.append(f'      <component group="{group}" name="{name}" version="{version}">')
        for _, block in sorted(files.items()):
            body += block
        body.append("      </component>")
    return "\n".join(lines[:first] + body + lines[last:])


def into(file, found):
    there = checksums(file)
    entries = {tuple(key): (value, "This try") for *key, value in json.load(open(found))["new"] if tuple(key) not in there}
    text = merge(file, entries)
    open(file, "w").write(text)


def table(committed, merged, *inputs):
    before = checksums(committed)
    new, changed, rounds = {}, [], {}
    for path in inputs:
        read = json.load(open(path))
        changed += read["changed"]
        for *key, value in read["new"]:
            new.setdefault(tuple(key), set()).add(value)
            rounds.setdefault(tuple(key), []).append(os.path.basename(path).removesuffix(".json"))
    known = {(group, name) for group, name, _, _ in before}
    groups = {group for group, _, _, _ in before}
    entries, bad = {}, []
    print(f"{len(new)} files without a checksum\n")
    for key in sorted(new):
        group, name, version, file = key
        values = new[key]
        server, theirs, kind, agrees = published(*key)
        good = values == {theirs} and agrees
        print(f"{'ok ' if good else 'BAD'} {group}:{name}:{version} {file}")
        print(f"      sha256 {', '.join(sorted(values))}")
        print(f"      {server}, whose .{kind} {'agrees' if agrees else 'does not agree'}; asked in {', '.join(sorted(rounds[key]))}")
        if group not in groups:
            print("      NEW GROUP: the file has nothing of it")
        elif (group, name) not in known:
            print("      a module the file has in no version")
        if good:
            entries[key] = (theirs, f"{server}, asked for by an empty cache only")
        else:
            bad.append(key)
    for *key, was, now in changed:
        print(f"WARNING: {':'.join(key)} has {was} in the file and would get {now}")
    open(merged, "w").write(merge(committed, entries))
    if bad or changed:
        sys.exit(f"{len(bad)} that don't agree, {len(changed)} that would change")


if __name__ == "__main__":
    {"added": added, "failed": failed, "into": into, "table": table}[sys.argv[1]](*sys.argv[2:])
