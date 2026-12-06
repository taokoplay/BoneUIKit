#!/usr/bin/env python3
"""Build one staged original simulator application and verify upstream versions + source fingerprints."""
import argparse
import json
import os
from pathlib import Path
import shlex
import shutil
import subprocess
import sys
from prepare import COMPONENTS, HOSTS, LOCK, dump, git, sha, snapshot, staged_file


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path)
    parser.add_argument('host', choices=HOSTS)
    parser.add_argument('--list', action='store_true', help='Record schemes and destinations first')
    args = parser.parse_args()
    root, host = args.run.resolve(strict=True), args.host
    inputs = json.loads((root / 'evidence/inputs.json').read_text())
    native = root / 'hosts' / host
    original = Path(inputs['hosts'][host])
    sdk = Path(inputs['sdk'])
    project = native / (host + '.xcodeproj')
    packages = root / 'caches' / host
    evidence = root / 'evidence'
    if packages.resolve(strict=True) != packages or not packages.is_dir():
        raise SystemExit('Expected an independent SourcePackages copy from prepare.py')
    for rel in ('project.pbxproj', LOCK):
        staged_file(native, original, Path(project.name) / rel)
    migrated = json.loads((evidence / (host + '-swift.json')).read_text())
    number = len(list(evidence.glob(host + '-attempt-*'))) + 1
    record = evidence / f'{host}-attempt-{number}'
    record.mkdir()
    temporary = root / 'temp' / host
    temporary.mkdir(parents=True, exist_ok=True)
    env = dict(os.environ, TMPDIR=str(temporary) + '/', GIT_ALLOW_PROTOCOL='file', GIT_TERMINAL_PROMPT='0', PYTHONDONTWRITEBYTECODE='1')
    # The SwiftPM repositories still carry upstream URLs. Resolve each to its verified local object store.
    for index, repo in enumerate(sorted((packages / 'repositories').iterdir())):
        remote = git(repo, 'config', 'remote.origin.url').decode().strip()
        env[f'GIT_CONFIG_KEY_{index}'] = 'url.' + repo.as_uri() + '.insteadOf'
        env[f'GIT_CONFIG_VALUE_{index}'] = remote
        env['GIT_CONFIG_COUNT'] = str(index + 1)
    base = ['xcodebuild', '-project', str(project), '-scheme', host, '-configuration', 'Debug',
            '-derivedDataPath', str(root / 'DerivedData' / host), '-clonedSourcePackagesDirPath', str(packages),
            '-scmProvider', 'system', '-disablePackageRepositoryCache', '-skipPackageUpdates',
            '-onlyUsePackageVersionsFromResolvedFile']
    def execute(name, command):
        with (record / (name + '.log')).open('wb') as log:
            log.write((shlex.join(command) + '\n').encode()); log.flush()
            return subprocess.run(command, cwd=native, env=env, stdout=log, stderr=subprocess.STDOUT).returncode
    manifest = json.loads(subprocess.check_output([
        'xcrun', 'swift', 'package', '--package-path', str(sdk), '--scratch-path', str(temporary / 'ManifestBuild'), 'dump-package'
    ], env=env))
    modules = ('BoneUIKit', *COMPONENTS)
    source_dirs = {t['name']: sdk / (t.get('path') or ('Sources/' + t['name']))
                   for t in manifest['targets'] if t['type'] == 'regular'}
    product, = [p for p in manifest['products'] if p['name'] == 'BoneUIKit']
    if product['targets'] != ['BoneUIKit'] or not set(modules).issubset(source_dirs):
        raise SystemExit(f'Expected the importable BoneUIKit umbrella and its five components in {sdk}')
    if args.list:
        for label, flags in [('schemes', ['-list']), ('destinations', ['-showdestinations'])]:
            execute(label, base + ['-resultBundlePath', str(record / (label + '.xcresult'))] + flags)
    if shutil.disk_usage(root).free < 4 * 2**30:
        raise SystemExit('Insufficient space for simulator intermediates')
    command = base + ['-destination', 'generic/platform=iOS Simulator', '-resultBundlePath', str(record / 'Build.xcresult'),
                      '-jobs', '4', 'ARCHS=arm64', 'ONLY_ACTIVE_ARCH=YES', 'COMPILER_INDEX_STORE_ENABLE=NO',
                      'CODE_SIGNING_ALLOWED=NO', 'DEBUG_INFORMATION_FORMAT=dwarf', 'build']
    source_files = [sdk / 'Package.swift']
    for module in modules:
        files = list(source_dirs[module].rglob('*.swift'))
        if not files:
            raise SystemExit(f'{module} sources have not been integrated into {sdk}')
        source_files.extend(files)
    fingerprint = {str(f.relative_to(sdk)): sha(f) for f in sorted(source_files)}
    dump(record / 'sdk-sources.json', fingerprint)
    rc = execute('build', command)
    baseline = json.loads((evidence / (host + '-sources.before.json')).read_text())
    protected = [str((project / LOCK).relative_to(native)), str((project / 'project.pbxproj').relative_to(native)), *migrated]
    live = snapshot(original, host)
    result = {'exitCode': rc, 'command': command,
              'pinsPreserved': json.loads((project / LOCK).read_text())['pins'] == json.loads((evidence / (host + '-expected-pins.json')).read_text()),
              'originalPilotPathsIdentical': all(live.get(k) == baseline[k] for k in protected),
              'otherOriginalFileChangesSinceCopy': sorted(k for k in set(live) | set(baseline) if live.get(k) != baseline.get(k)),
              'originalGitStatusIdentical': git(original, 'status', '--porcelain=v1', '--untracked-files=all') == (evidence / (host + '-status.before')).read_bytes(),
              'sdkInputsStable': all(sha(sdk / name) == digest for name, digest in fingerprint.items())}
    dump(record / 'result.json', result)
    print(json.dumps({k: v for k,v in result.items() if k != 'command'}), record)
    return 0 if rc == 0 and result['pinsPreserved'] and result['originalPilotPathsIdentical'] and result['sdkInputsStable'] else 1


if __name__ == '__main__':
    sys.exit(main())
