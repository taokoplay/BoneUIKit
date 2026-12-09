#!/usr/bin/env python3
"""为每个 SwiftPM library 建立独立动态库消费者并检查真实 Xcode 构建图。"""
import argparse
import json
from pathlib import Path
import re
import subprocess
import tempfile

TYPES = {
    'BoneShellKit': 'BoneTabBarController',
    'BoneTableKit': 'BoneTableView',
    'BoneTabsKit': 'BoneTabsView',
    'BoneSliderKit': 'BoneSlider',
    'BoneZoomImageKit': 'BoneZoom',
}


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--package', type=Path, default=Path(__file__).resolve().parents[1])
    parser.add_argument('--output', type=Path, help='新的结果目录，默认使用系统临时目录')
    args = parser.parse_args()
    package = args.package.resolve()
    output = args.output.resolve() if args.output else Path(tempfile.mkdtemp(prefix='boneuikit-products-'))
    output.mkdir(parents=True, exist_ok=True)
    consumer = output / 'Consumer'
    consumer.mkdir(exist_ok=False)
    manifest = json.loads(subprocess.check_output(['xcrun', 'swift', 'package', '--package-path', str(package), '--scratch-path', str(output/'PackageBuild'), 'dump-package']))
    assert manifest['name'] == 'BoneUIKit' and not manifest['dependencies']
    assert manifest['platforms'][0]['version'] == '15.0'
    products = {p['name']: p['targets'] for p in manifest['products']}
    modules = set(TYPES)
    assert set(products) == modules | {'BoneUIKit'}
    assert all(products[name] == [name] for name in products)
    expected_targets = {name: {name} for name in modules}
    for name in ('BoneShellKit', 'BoneTableKit'):
        expected_targets[name].add('BoneScrollSupport')
    expected_targets['BoneUIKit'] = {'BoneUIKit', 'BoneScrollSupport', *modules}
    package_targets = {target['name'] for target in manifest['targets']}
    fixture = Path(__file__).resolve().parent / 'Fixtures' / 'UnifiedConsumer.swift'
    unified_source = fixture.read_text()
    assert re.findall(r'^import (\w+)$', unified_source, re.M) == ['BoneUIKit']
    libraries, targets = [], []
    for product in products:
        consumer_name = product + 'Consumer'
        libraries.append(f'.library(name: "{consumer_name}", type: .dynamic, targets: ["{consumer_name}"])')
        targets.append(f'.target(name: "{consumer_name}", dependencies: [.product(name: "{product}", package: "{package.name.lower()}")])')
        folder = consumer / 'Sources' / consumer_name
        folder.mkdir(parents=True)
        if product == 'BoneUIKit':
            source = unified_source
        else:
            source = f'import {product}\n@MainActor public func exportedType() -> Any.Type {{ {TYPES[product]}.self }}\n'
        (folder / 'Entry.swift').write_text(source)
    (consumer / 'Package.swift').write_text('// swift-tools-version: 5.9\nimport PackageDescription\nlet package = Package(name: "ProductChecks", platforms: [.iOS(.v15)],\nproducts: [\n' + ',\n'.join(libraries) + '],\ndependencies: [.package(path: ' + json.dumps(str(package), ensure_ascii=False) + ')],\ntargets: [\n' + ',\n'.join(targets) + '])\n')
    results = {}
    for product in products:
        expected = expected_targets[product]
        scheme = product + 'Consumer'
        log = output / (scheme + '.log')
        with log.open('w') as sink:
            status = subprocess.run(['xcodebuild', '-scheme', scheme, '-destination', 'generic/platform=iOS Simulator', '-derivedDataPath', str(output/'Build'), '-jobs', '4', 'ARCHS=arm64', 'CODE_SIGNING_ALLOWED=NO', 'build'], cwd=consumer, stdout=sink, stderr=subprocess.STDOUT).returncode
        text = log.read_text(errors='replace')
        graph = re.findall(r"^    Target '([^']+)' in project '([^']+)'", text, re.M)
        observed = sorted({target for target, project in graph if project == 'BoneUIKit' and target in package_targets})
        includes_popover = any(project == 'BonePopoverKit' for _, project in graph)
        if status or '** BUILD SUCCEEDED **' not in text or set(observed) != expected or includes_popover:
            raise SystemExit(f'{scheme} 依赖或构建失败 {observed}，详见 {log}\n' + '\n'.join(line[:900] for line in text.splitlines() if 'error:' in line)[:2400])
        results[product] = observed
        print(f'{product}: {", ".join(observed)}', flush=True)
    (output/'products.json').write_text(json.dumps(results, indent=2) + '\n')
    print(output/'products.json')


if __name__ == '__main__':
    main()
