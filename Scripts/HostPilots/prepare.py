#!/usr/bin/env python3
"""Stage current native app trees and pinned packages for the two BoneUIKit pilots (macOS)."""
import argparse
import ctypes
import hashlib
import json
import os
from pathlib import Path
import re
import shutil
import subprocess


HOSTS = ('NiceBook-iOS', 'ParsingBook')
COMPONENTS = ('BoneShellKit', 'BoneTableKit', 'BoneTabsKit', 'BoneSliderKit', 'BoneZoomImageKit')
LOCK = Path('project.xcworkspace/xcshareddata/swiftpm/Package.resolved')
EXCLUDE = {'.git', '.build', 'build', '.swiftpm', 'xcuserdata', 'DerivedData',
           'node_modules', '__pycache__', '.DS_Store'}


def git(repo, *args):
    return subprocess.check_output(['git', '--no-optional-locks', '-C', repo, *args])


def sha(path):
    return hashlib.sha256(path.read_bytes()).hexdigest()


def dump(path, value):
    path.write_text(json.dumps(value, indent=2, ensure_ascii=False) + '\n')


def copy_tree(source, dest):
    # clonefile creates independent directory entries and copy-on-write file extents.
    # On another filesystem copy only the selected inputs, respecting the free-space guard.
    def copy_file(src, dst):
        if ctypes.CDLL(None).clonefile(os.fsencode(src), os.fsencode(dst), 0):
            shutil.copy2(src, dst)
        return dst
    if source.is_dir():
        shutil.copytree(source, dest, symlinks=True, copy_function=copy_file,
                        ignore=lambda folder, names: EXCLUDE.intersection(names))
    else:
        dest.parent.mkdir(parents=True, exist_ok=True)
        copy_file(source, dest)


def copy_native(source, dest, items):
    for name in items:
        copy_tree(source / name, dest / name)


def staged_file(root, original, relative):
    path = root / relative
    if (root not in path.parents or path.resolve(strict=True) != path or
            path.stat().st_nlink != 1 or path.samefile(original / relative)):
        raise SystemExit(f'Expected an independent staged file: {path}')
    return path


def snapshot(root, host):
    proj = root / (host + '.xcodeproj')
    items = [proj / 'project.pbxproj', proj / LOCK]
    for folder in (root / host, root / (host + 'Tests'), root / (host + 'UITests')):
        if folder.is_dir():
            items += [p for p in folder.rglob('*') if p.is_file() and not EXCLUDE.intersection(p.relative_to(root).parts)]
    return {str(p.relative_to(root)): sha(p) for p in sorted(items)}


def stage_cache(source, dest, pins, extra):
    subprocess.run(['/bin/cp', '-cR', source, dest], check=True)
    for folder, dirs, names in os.walk(dest / 'checkouts'):
        # Rebase Git's local origins, alternates and any nested submodule worktrees to this copy.
        if Path(folder).name == 'objects':
            dirs[:] = [name for name in dirs if name == 'info']
        for name in set(names).intersection({'config', 'alternates', '.git', 'gitdir'}):
            f = Path(folder) / name
            if f.is_symlink():
                continue
            before = f.read_bytes()
            after = before.replace(os.fsencode(source), os.fsencode(dest))
            if after != before:
                f.chmod(f.stat().st_mode | 0o200)  # Xcode protects checkout metadata from writes.
                f.write_bytes(after)
    for pin in pins:
        ident = pin['identity']
        def candidates(base):
            return [p for p in base.glob('*') if p.name.rsplit('-', 1)[0].lower() == ident]
        def has_object(repo):
            return subprocess.run(['git', '--no-optional-locks', '-C', repo, 'cat-file', '-e',
                                   pin['state']['revision'] + '^{commit}'], capture_output=True).returncode == 0
        repos = dest / 'repositories'
        if not any(has_object(p) for p in candidates(repos)):
            spare = next((p for p in candidates(extra) if has_object(p)), None)
            if spare is None or (repos / spare.name).exists():
                raise SystemExit(f"No isolated cache candidate for {ident} at {pin['state']['revision']}")
            subprocess.run(['/bin/cp', '-cR', spare, repos / spare.name], check=True)


def once(text, old, new):
    if text.count(old) != 1:
        raise ValueError(f'Unexpected project anchor count {text.count(old)}: {old[:95]!r}')
    return text.replace(old, new)


def wire_project(proj, host, sdk):
    path = proj / 'project.pbxproj'
    text = path.read_text()
    graph = json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', path]))
    objects = graph['objects']
    app, = [o for o in objects.values() if o['isa'] == 'PBXNativeTarget' and o['name'] == host]
    frameworks, = [objects[k] for k in app['buildPhases'] if objects[k]['isa'] == 'PBXFrameworksBuildPhase']
    products = [k for k in app['packageProductDependencies'] if objects[k]['productName'] in ('BoneUIKit', *COMPONENTS)]
    keep = next(k for k in products if objects[k]['productName'] in ('BoneShellKit', 'BoneUIKit'))
    package = objects[keep]['package']
    local = package + ' /* XCLocalSwiftPackageReference "BoneUIKit" */'
    packages = {objects[k]['package'] for k in products}
    if any(o.get('package') in packages and k not in products for k, o in objects.items()):
        raise ValueError('Another target also uses the pilot package reference')

    # Edit only entries in the app's product graph and keep all unrelated project text verbatim.
    def definition(key):
        pattern = r'^\t\t' + key + r' /\* [^\n]*? \*/ = \{(?:[^\n]*\};\n|\n.*?^\t\t\};\n)'
        match, = re.findall(pattern, text, flags=re.M | re.S)
        return match

    def listing(key):
        match, = re.findall(r'^\t\t\t\t' + key + r' /\* [^\n]*? \*/,\n', text, flags=re.M)
        return match

    for dep in products:
        name = objects[dep]['productName']
        build, = [k for k in frameworks['files'] if objects[k].get('productRef') == dep]
        if dep != keep:
            for key in (build, dep):
                text = once(text, definition(key), '')
                text = once(text, listing(key), '')
        else:
            entry = definition(dep)
            text = once(text, entry, once(entry, f'productName = {name};', 'productName = BoneUIKit;'))
            text = text.replace(f'{dep} /* {name} */', f'{dep} /* BoneUIKit */')
            text = text.replace(f'{build} /* {name} in Frameworks */', f'{build} /* BoneUIKit in Frameworks */')

    removed_pins = set()
    for key in packages:
        ref = objects[key]
        if ref['isa'] == 'XCRemoteSwiftPackageReference':
            identity = Path(ref['repositoryURL']).stem.lower()
            if identity not in {n.lower() for n in ('BoneUIKit', *COMPONENTS)}:
                raise ValueError(f'Unexpected SDK product origin: {ref}')
            removed_pins.add(identity)
        text = once(text, definition(key), '')
        line = listing(key)
        if key == package:
            text = once(text, 'package = ' + line.strip().rstrip(',') + ';', 'package = ' + local + ';')
            text = once(text, line, '\t\t\t\t' + local + ',\n')
        else:
            text = once(text, line, '')
    marker = '/* Begin XCLocalSwiftPackageReference section */\n'
    if marker not in text:
        remote = '/* Begin XCRemoteSwiftPackageReference section */'
        text = once(text, remote, marker + '/* End XCLocalSwiftPackageReference section */\n\n' + remote)
    local_ref = (f'\t\t{local} = {{\n\t\t\tisa = XCLocalSwiftPackageReference;\n'
                 f'\t\t\trelativePath = {json.dumps(str(sdk), ensure_ascii=False)};\n\t\t}};\n')
    path.write_text(once(text, marker, marker + local_ref))
    subprocess.run(['/usr/bin/plutil', '-lint', path], check=True)
    lock = json.loads((proj / LOCK).read_text())
    pins = [p for p in lock['pins'] if p['identity'] not in removed_pins]
    if host == HOSTS[0]:
        assert next(p for p in pins if p['identity'] == 'bonepopoverkit')['state']['version'] == '0.6.1'
    if pins != lock['pins']:
        dump(proj / LOCK, dict(lock, pins=pins))
    return pins


def main():
    ap = argparse.ArgumentParser(description=__doc__)
    for key in ['nice', 'parsing', 'sdk', 'nice-cache', 'parsing-cache', 'out']:
        ap.add_argument('--' + key, type=Path, required=True)
    ap.add_argument('--extra-repositories', type=Path, default=Path.home() / 'Library/Caches/org.swift.swiftpm/repositories')
    args = ap.parse_args()
    out = args.out.resolve()
    roots = [x.resolve() for x in (args.nice, args.parsing)]
    caches = [x.resolve() for x in (args.nice_cache, args.parsing_cache)]
    sdk = args.sdk.resolve(strict=True)
    inputs = [*roots, *caches, sdk, args.extra_repositories.resolve(), roots[1].parent / 'ParsingBookLib']
    for p in inputs:
        if out == p or out in p.parents or p in out.parents:
            raise SystemExit(f'Output overlaps input {p}')
    out.mkdir(parents=False, exist_ok=False)
    free = shutil.disk_usage(out).free
    if free < 8 * 2**30:
        raise SystemExit(f'Scratch has {free // 2**20} MiB available. Select another volume for simulator build products.')
    evidence = out / 'evidence'
    evidence.mkdir()
    (out / 'caches').mkdir()
    (out / 'hosts').mkdir()
    dump(evidence / 'inputs.json', {'availableBytes': free, 'sdk': str(sdk), 'hosts': dict(zip(HOSTS, map(str, roots))), 'sourceCaches': list(map(str, caches))})
    for host, source, cache in zip(HOSTS, roots, caches):
        dest = out / 'hosts' / host
        dest.mkdir()
        proj_name = host + '.xcodeproj'
        items = [h for h in (host, host + 'Tests', host + 'UITests', proj_name) if (source / h).is_dir()]
        copy_native(source, dest, items)
        if host == 'ParsingBook':
            for item in ['verify_markdown_resources.py', 'markdown-resources.json']:
                copy_tree(source / 'scripts' / item, dest / 'scripts' / item)
            for rel in re.findall(r'\brelativePath = "?(Frameworks/[^";]+)"?;', (dest / proj_name / 'project.pbxproj').read_text()):
                copy_tree(source / rel, dest / rel)
            copy_tree(source.parent / 'ParsingBookLib/PromiseKit', dest.parent / 'ParsingBookLib/PromiseKit')
        baseline = snapshot(source, host)
        if snapshot(dest, host) != baseline:
            raise SystemExit(f'Live source tree differed while staging {host}')
        dump(evidence / (host + '-sources.before.json'), baseline)
        (evidence / (host + '-status.before')).write_bytes(git(source, 'status', '--porcelain=v1', '--untracked-files=all'))
        (evidence / (host + '-HEAD')).write_bytes(git(source, 'rev-parse', 'HEAD'))
        for rel in ('project.pbxproj', LOCK):
            staged_file(dest, source, Path(proj_name) / rel)
        pins = wire_project(dest / proj_name, host, sdk)
        dump(evidence / (host + '-expected-pins.json'), pins)
        stage_cache(cache, out / 'caches' / host, pins, args.extra_repositories)
        print(f'{host}: {len(baseline)} native files fingerprinted; {len(pins)} exact remote pins staged', flush=True)


if __name__ == '__main__':
    main()
