"""Stage unmodified sources in a disposable work directory and build one optimized probe."""
import datetime
import fnmatch
import hashlib
import json
from pathlib import Path
import plistlib
import shutil
import subprocess

PRODUCTS = ('BoneUIKit',)
LEGACY = ('BonePageView/BonePageView.swift', 'BonePageView/BonePageButton.swift',
          'BoneSlider/BoneSlider.swift', 'BoneSlider/HapticManager.swift',
          'BoneZoomImage/BoneZoom.swift', 'BoneZoomImage/BoneZoomDelegate.swift',
          'BoneZoomImage/BoneZoom+Extension.swift', 'BoneTools/Extension/UIView+Geometry.swift',
          'BoneTools/Extension/UIColor+Extension.swift', 'AppConfig/AppColor.swift')
HERE = Path(__file__).resolve().parent


def dump(path, value):
    path.write_text(json.dumps(value, indent=2, sort_keys=True) + '\n')


def git_head(path):
    r = subprocess.run(['git', '-C', str(path), 'rev-parse', 'HEAD'], capture_output=True, text=True)
    return r.stdout.strip() if r.returncode == 0 else None


def signing(device, bundle):
    identities = subprocess.check_output(['security', 'find-identity', '-v', '-p', 'codesigning']).decode()
    candidates = []
    for directory in ('Library/Developer/Xcode/UserData/Provisioning Profiles', 'Library/MobileDevice/Provisioning Profiles'):
        for f in (Path.home() / directory).glob('*.mobileprovision'):
            raw = f.read_bytes()
            start, end = raw.find(b'<?xml'), raw.find(b'</plist>')
            if start < 0 or end < start:
                continue
            p = plistlib.loads(raw[start:end+8])
            e = p['Entitlements']
            pattern = e.get('application-identifier', '.').split('.', 1)[-1]
            if (not e.get('get-task-allow') or not fnmatch.fnmatchcase(bundle, pattern) or
                    p['ExpirationDate'] <= datetime.datetime.now(datetime.timezone.utc).replace(tzinfo=None) or
                    device.lower() not in {x.lower() for x in p.get('ProvisionedDevices', [])}):
                continue
            for cert in p['DeveloperCertificates']:
                digest = hashlib.sha1(cert).hexdigest().upper()
                if digest in identities:
                    candidates.append((p['ExpirationDate'], str(f), p['TeamIdentifier'][0], p['ApplicationIdentifierPrefix'][0], digest))
    if not candidates:
        raise RuntimeError('No installed development identity/profile matches the selected device and isolated probe bundle.')
    return max(candidates)[1:]


def make_spec(work, bundle, products=PRODUCTS):
    info = {'CFBundleDisplayName': 'Controls Performance Probe', 'UILaunchScreen': {},
            'UIApplicationSceneManifest': {'UIApplicationSupportsMultipleScenes': False, 'UISceneConfigurations': {}},
            'UISupportedInterfaceOrientations': ['UIInterfaceOrientationPortrait']}
    settings = {'PRODUCT_BUNDLE_IDENTIFIER': bundle, 'MARKETING_VERSION': '1.0', 'CURRENT_PROJECT_VERSION': '1',
                'SWIFT_OBJC_BRIDGING_HEADER': 'Probe/Footprint.h', 'SWIFT_OPTIMIZATION_LEVEL': '-O',
                'SWIFT_COMPILATION_MODE': 'wholemodule', 'SWIFT_VERSION': '5.0', 'TARGETED_DEVICE_FAMILY': '1,2'}
    spec = {'name': 'ControlsProbe', 'options': {'deploymentTarget': {'iOS': '15.0'}},
            'packages': {'BoneUIKit': {'path': 'BoneUIKit'}} if products else {},
            'targets': {'ControlsProbe': {'type': 'application', 'platform': 'iOS', 'sources': [
                'Probe', 'Original', {'path': 'BoneSliderIcon.bundle', 'type': 'folder', 'buildPhase': 'resources'}],
                'dependencies': [{'package': 'BoneUIKit', 'product': p} for p in products],
                'settings': {'base': settings}, 'info': {'path': 'Info.plist', 'properties': info}}},
            'schemes': {'ControlsProbe': {'build': {'targets': {'ControlsProbe': 'all'}}, 'run': {'config': 'Release'}}}}
    dump(work / 'project.json', spec)
    subprocess.run(['xcodegen', 'generate', '--spec', 'project.json'], cwd=work, check=True, stdout=subprocess.DEVNULL)


def stage(work, book, kit):
    # The project, package resolution, derived data, resource processing and logs all live under work.
    (work / 'Original').mkdir()
    shutil.copytree(HERE / 'Probe', work / 'Probe')
    custom = book / 'ParsingBook/Custom'
    hashes = {}
    for name in LEGACY:
        dest = work / 'Original' / Path(name).name
        shutil.copyfile(custom / name, dest)
        hashes['ParsingBook/Custom/' + name] = hashlib.sha256(dest.read_bytes()).hexdigest()
    shutil.copytree(custom / 'BoneSlider/BoneSliderIcon.bundle', work / 'BoneSliderIcon.bundle')
    for f in (work / 'BoneSliderIcon.bundle').rglob('*'):
        if f.is_file():
            hashes['ParsingBook/Custom/BoneSlider/' + str(f.relative_to(work))] = hashlib.sha256(f.read_bytes()).hexdigest()
    pkg = work / 'BoneUIKit'
    pkg.mkdir()
    shutil.copyfile(kit / 'Package.swift', pkg / 'Package.swift')
    # Keep the real manifest, resource declarations and module boundaries. Never resolve a package in the input tree.
    for directory in ('Sources', 'Tests'):
        shutil.copytree(kit / directory, pkg / directory, ignore=shutil.ignore_patterns('.DS_Store'))
    manifest = json.loads(subprocess.check_output([
        'xcrun', 'swift', 'package', '--package-path', str(pkg), '--scratch-path', str(work / 'ManifestBuild'), 'dump-package'
    ]))
    files = [pkg / 'Package.swift']
    for target in manifest['targets']:
        if target['type'] != 'regular':
            continue
        name = target['name']
        source = pkg / target['path']
        if not list(source.rglob('*.swift')):
            raise RuntimeError('Production sources unavailable for ' + name)
        files.extend(f for f in source.rglob('*') if f.is_file())
    for f in files:
        hashes['BoneUIKit/' + str(f.relative_to(pkg))] = hashlib.sha256(f.read_bytes()).hexdigest()
    for f in (work / 'Probe').glob('*'):
        hashes['Harness/Probe/' + f.name] = hashlib.sha256(f.read_bytes()).hexdigest()
    return {'xcode': subprocess.check_output(['xcodebuild', '-version']).decode().strip(),
            'configuration': 'Release -O whole-module Swift 5', 'originalHEAD': git_head(book),
            'extractedHEAD': git_head(kit), 'compiledInputSHA256': hashes}


def compile_app(work, device, mode, bundle):
    sdk = 'iphoneos' if mode == 'device' else 'iphonesimulator'
    credentials = signing(device, bundle) if mode == 'device' else None
    cmd = ['xcodebuild', 'build', '-project', 'ControlsProbe.xcodeproj', '-scheme', 'ControlsProbe',
           '-configuration', 'Release', '-sdk', sdk, '-destination', 'generic/platform=' + ('iOS' if mode == 'device' else 'iOS Simulator'),
           '-derivedDataPath', 'DD', '-jobs', '4', 'CODE_SIGNING_ALLOWED=NO']
    with (work / 'build-private.log').open('w') as log:
        if subprocess.run(cmd, cwd=work, stdout=log, stderr=subprocess.STDOUT).returncode:
            raise RuntimeError('Release build failed. Inspect the private build log in the work directory.')
    app = work / 'DD/Build/Products' / ('Release-' + sdk) / 'ControlsProbe.app'
    if credentials:
        profile, team, prefix, cert = credentials
        shutil.copyfile(profile, app / 'embedded.mobileprovision')
        entitlements = work / 'signing-private.plist'
        entitlements.write_bytes(plistlib.dumps({'application-identifier': prefix + '.' + bundle,
            'com.apple.developer.team-identifier': team, 'get-task-allow': True}))
        for library in sorted((app / 'Frameworks').glob('*')):
            subprocess.run(['codesign', '--force', '--sign', cert, str(library)], check=True, capture_output=True)
        subprocess.run(['codesign', '--force', '--sign', cert, '--entitlements', str(entitlements), str(app)], check=True, capture_output=True)
        subprocess.run(['codesign', '--verify', '--strict', str(app)], check=True, capture_output=True)
    return app
