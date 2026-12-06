#!/usr/bin/env python3
"""Audit the staged Xcode object graph, lockfiles, real binding sites and the original native trees."""
import argparse
import difflib
import json
from pathlib import Path
import re
import subprocess
from migrate import ALBUM, SLIDER, ZOOM, LEGACY_GEOMETRY, CONDITIONAL, IMPORT, QUALIFIER, SDK_MODULE
from prepare import COMPONENTS, HOSTS, LOCK, dump, git, snapshot


def verify_swift(copy, host, snapshot_files):
    old_import = re.compile(r'(?m)^[ \t]*(?:(?:@\w+|public|internal|package|private|fileprivate)[ \t]+)*'
                            r'import[ \t]+(?:\w+[ \t]+)?(?:' + SDK_MODULE + r')\b')
    sdk_files = set()
    for rel in snapshot_files:
        if not rel.endswith('.swift'):
            continue
        text = (copy / rel).read_text()
        assert not old_import.search(text), rel
        assert not any(m['module'] for m in QUALIFIER.finditer(text)), rel
        for block in CONDITIONAL.split(text):
            modules = [m['module'] for m in IMPORT.finditer(block)]
            if 'BoneUIKit' in modules:
                assert modules == ['BoneUIKit'], rel
                sdk_files.add(rel)
    assert sdk_files, f'No {host} SDK imports'
    if host == 'ParsingBook':
        for rel, bindings in ((ALBUM, ('BoneUIKit.BoneTabsView(', 'control.onSelectionChanged =')),
                              (SLIDER, ('BoneUIKit.BoneSlider(', 'ReadChapterView: BoneUIKit.BoneSliderDelegate',
                                        'func sliderDidEndSliding(_ slider: BoneUIKit.BoneSlider,')),
                              (ZOOM, ('BoneUIKit.BoneZoom.present(', 'preview.replacePreviewImage(fullImage)'))):
            assert rel in sdk_files and all(b in (copy / rel).read_text() for b in bindings), rel
        for rel in LEGACY_GEOMETRY:
            assert 'let sourceGeometry: ParsingBook.BoneZoomSourceGeometry =' in (copy / rel).read_text(), rel
    return sdk_files


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path)
    root = parser.parse_args().run.resolve(strict=True)
    ev = root / 'evidence'
    inputs = json.loads((ev / 'inputs.json').read_text())
    summary = {}
    for host in HOSTS:
        copy = root / 'hosts' / host
        source = Path(inputs['hosts'][host])
        proj = copy / (host + '.xcodeproj')
        config = proj / 'project.pbxproj'
        graph = json.loads(subprocess.check_output(['plutil', '-convert', 'json', '-o', '-', config]))
        objs = graph['objects']
        package_refs = objs[graph['rootObject']]['packageReferences']
        local_ref, = [p for p in package_refs if objs[p]['isa'] == 'XCLocalSwiftPackageReference' and objs[p]['relativePath'] == inputs['sdk']]
        native, = [obj for obj in objs.values() if obj.get('isa') == 'PBXNativeTarget' and obj['name'] == host]
        fw, = [objs[phase] for phase in native['buildPhases'] if objs[phase]['isa'] == 'PBXFrameworksBuildPhase']
        linked = [objs[b].get('productRef') for b in fw['files']]
        dependencies = [obj for obj in native['packageProductDependencies'] if objs[obj].get('package') == local_ref]
        names = [objs[d]['productName'] for d in dependencies]
        assert names == ['BoneUIKit'] and linked.count(dependencies[0]) == 1, names
        assert not any(o.get('productName') in COMPONENTS for o in objs.values())
        removed = {n.lower() for n in ('BoneUIKit', *COMPONENTS)}
        assert not any(Path(objs[p].get('repositoryURL', '')).stem.lower() in removed for p in package_refs)
        pins = json.loads((proj / LOCK).read_text())['pins']
        assert pins == json.loads((ev / (host + '-expected-pins.json')).read_text())
        original_pins = json.loads((source / proj.name / LOCK).read_text())['pins']
        assert pins == [pin for pin in original_pins if pin['identity'] not in removed]
        if host == HOSTS[0]:
            pop, = [objs[d] for d in linked if d and objs[d].get('productName') == 'BonePopoverKit']
            pop_ref = objs[pop['package']]
            assert pop_ref['isa'] == 'XCRemoteSwiftPackageReference' and Path(pop_ref['repositoryURL']).stem == 'BonePopoverKit'
            assert pop_ref['requirement'] == {'kind':'exactVersion','version':'0.6.1'}
        baseline = json.loads((ev / (host + '-sources.before.json')).read_text())
        actual = snapshot(copy, host)
        changed = sorted(k for k in set(baseline) | set(actual) if baseline.get(k) != actual.get(k))
        project_files = {str(config.relative_to(copy)), str((proj / LOCK).relative_to(copy))}
        swift = json.loads((ev / (host + '-swift.json')).read_text())
        assert set(changed) - project_files == set(swift), changed
        assert all(actual.get(rel) == digest for rel, digest in swift.items())
        sdk_files = verify_swift(copy, host, actual)
        expected = project_files.union(swift, sdk_files)
        if host == 'ParsingBook':
            expected.update(LEGACY_GEOMETRY)
        parse_files = sorted(expected - project_files)
        subprocess.run(['xcrun', 'swiftc', '-frontend', '-parse', *[str(copy / p) for p in parse_files]], check=True)
        live = snapshot(source, host)
        drift = sorted(k for k in set(baseline) | set(live) if baseline.get(k) != live.get(k))
        assert not set(drift).intersection(expected), drift
        status_after = git(source, 'status', '--porcelain=v1', '--untracked-files=all')
        (ev / (host + '-status.after')).write_bytes(status_after)
        relative = str(config.relative_to(copy))
        diff = difflib.unified_diff((source / relative).read_text().splitlines(True), config.read_text().splitlines(True), 'a/' + relative, 'b/' + relative)
        (ev / (host + '-project.diff')).write_text(''.join(diff))
        summary[host] = {'nativeFilesChecked': len(baseline), 'changedInCopy': changed, 'localProductsLinkedOnce':sorted(names),
                         'umbrellaSwiftFiles':len(sdk_files), 'retainedPins':len(pins), 'originalPilotPathsIdentical':True,
                         'otherOriginalFileChangesSinceCopy':drift,
                         'originalStatusIdentical':status_after == (ev / (host + '-status.before')).read_bytes()}
    dump(ev / 'static.json', summary)
    print(json.dumps(summary, indent=2))


if __name__ == '__main__':
    main()
