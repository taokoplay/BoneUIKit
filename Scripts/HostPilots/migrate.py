#!/usr/bin/env python3
"""Migrate SDK imports and three real ParsingBook bindings in disposable host copies."""
import argparse
import difflib
import json
from pathlib import Path
import re
from prepare import COMPONENTS, HOSTS, dump, sha, staged_file


ALBUM = 'ParsingBook/View/AIImageAssetLibrary/Character/Info/AICharacterInfoAlbumCell.swift'
SLIDER = 'ParsingBook/View/BookRead/ReadMenuView/ReadChapterView.swift'
ZOOM = 'ParsingBook/View/AIImageAssetLibrary/Character/AIUnlinkedCharacterAssetController.swift'
LEGACY_GEOMETRY = ('ParsingBook/View/BookRead/PageView/BookPageController.swift',
                   'ParsingBook/Custom/BoneReader/ReadController/ChunkScroll/ReadChunkScrollController.swift')


SDK_MODULE = '|'.join(COMPONENTS)
IMPORT = re.compile(r'^(?P<indent>[ \t]*)import[ \t]+(?P<module>UIKit|BoneUIKit|' + SDK_MODULE +
                    r')[ \t]*(?P<comment>//[^\r\n]*)?(?P<end>\r?\n|$)', re.M)
CONDITIONAL = re.compile(r'(?m)^(?=[ \t]*#(?:if|elseif|else|endif)\b)')
# Only replace a module qualifier in code. Preserve documentation, resource names and messages.
QUALIFIER = re.compile(r'//[^\n]*|/\*.*?\*/|"(?:\\.|[^"\\])*"|\b(?P<module>' + SDK_MODULE + r')\.(?=[A-Z])', re.S)


def umbrella_imports(text, pilot=False):
    blocks = CONDITIONAL.split(text)
    for index, block in enumerate(blocks):
        imports = list(IMPORT.finditer(block))
        if not imports or not (pilot or any(m['module'] != 'UIKit' for m in imports)):
            continue
        def replace(m):
            comment = m['comment'] or ''
            if m.start() == imports[0].start():
                return m['indent'] + 'import BoneUIKit' + (' ' + comment if comment else '') + m['end']
            return m['indent'] + comment + m['end'] if comment else ''
        blocks[index] = IMPORT.sub(replace, block)
    return QUALIFIER.sub(lambda m: 'BoneUIKit.' if m['module'] else m[0], ''.join(blocks))


def geometry_type(text):
    typed = 'let sourceGeometry: ParsingBook.BoneZoomSourceGeometry = '
    return text if typed in text else sub(text, 'let sourceGeometry = ', typed)


def sub(text, before, after, count=1):
    if text.count(before) != count:
        raise ValueError(f'Expected {count} occurrences of {before!r}')
    return text.replace(before, after)


def album(text):
    if 'lazy var albumControl: BoneUIKit.BoneTabsView' in text:
        return text
    text = sub(text, 'lazy var albumControl: UISegmentedControl', 'lazy var albumControl: BoneUIKit.BoneTabsView')
    text = sub(text, '''        let control = UISegmentedControl(items: ["定妆照", "其他照片"])
        control.selectedSegmentIndex = 0
        control.addTarget(self, action: #selector(albumAction), for: .valueChanged)''', '''        let control = BoneUIKit.BoneTabsView(titles: ["定妆照", "其他照片"])
        control.select(index: 0, animated: false)
        control.onSelectionChanged = { [weak self] index in self?.onPageSelect?(index) }''')
    return sub(text, '    @objc private func albumAction() { onPageSelect?(albumControl.selectedSegmentIndex) }\n', '')


def slider(text):
    if 'private lazy var slider: BoneUIKit.BoneSlider =' in text:
        return text
    text = sub(text, 'private lazy var slider: BoneSlider =', 'private lazy var slider: BoneUIKit.BoneSlider =')
    text = sub(text, 'let slider = BoneSlider(frame: CGRect(x: left, y: 0, width: width, height: 20), mode: .slide)', '''let slider = BoneUIKit.BoneSlider(
            frame: CGRect(x: left, y: 0, width: width, height: 20), mode: .slide, defaultValue: 0
        )''')
    text = sub(text, 'slider.isTapGestureEnabled = false', '''slider.stepValue = 1
        slider.addTarget(self, action: #selector(progressChanged), for: .valueChanged)''')
    text = sub(text, 'self.slider.maxValue = CGFloat(self.bookData.chapterCount - 1)', 'self.slider.maximumValue = CGFloat(max(0, self.bookData.chapterCount - 1))')
    text = sub(text, 'self.slider.maxValue = CGFloat(pageDatas.count - 1)', 'self.slider.maximumValue = CGFloat(max(0, pageDatas.count - 1))', 2)
    text = sub(text, '            self.slider.minValue = 0\n            self.slider.stepValue = 1\n', '', 3)
    text = sub(text, 'Int(self.slider.maxValue)', 'Int(self.slider.maximumValue)')
    for expression, count in [('CGFloat(self.bookData.position)', 1), ('CGFloat(pagePosition)', 2), ('CGFloat(position)', 4)]:
        text = sub(text, f'self.slider.setValue({expression})', f'self.slider.setValue({expression}, animated: false)', count)
    text = sub(text, '''        self.slider.minColor = data.menuFont.checkColor(0.1)
        self.slider.maxColor = data.menuFont.checkColor(0.1)
        self.slider.buttonColor = UIColor.white.withAlphaComponent(0.9)''', '''        var appearance = self.slider.appearance
        appearance.progressColor = data.menuFont.checkColor(0.1)
        appearance.trackColor = data.menuFont.checkColor(0.1)
        appearance.thumbColor = UIColor.white.withAlphaComponent(0.9)
        self.slider.appearance = appearance''')
    text = sub(text, 'ReadChapterView: BoneSliderDelegate', 'ReadChapterView: BoneUIKit.BoneSliderDelegate')
    text = sub(text, 'func sliderDidSlide(_ slider: BoneSlider, value: CGFloat) {', '''@objc private func progressChanged() {
        let value = slider.value''')
    return sub(text, 'func sliderDidEndSliding(_ slider: BoneSlider,', 'func sliderDidEndSliding(_ slider: BoneUIKit.BoneSlider,')


def zoom(text):
    if 'let preview = BoneUIKit.BoneZoom.present(' in text:
        return text
    return sub(text, '''        guard let image = AIImageManager.shared.loadImage(from: asset.relativePath) else {
            BoneHUD.shared.show(status: "图片文件不存在或已被清理", showType: .error)
            return
        }
        let cell = collectionView.cellForItem(at: indexPath) as? AIImageAssetGridCell
        let sourceFrame = cell?.convert(cell?.imageView.frame ?? .zero, to: view)
        BoneZoom.present(
            image: image,
            from: self,
            sourceFrame: sourceFrame,
            actions: []
        )''', '''        let path = asset.relativePath
        let sourceView = (collectionView.cellForItem(at: indexPath) as? AIImageAssetGridCell)?.imageView
        guard AIImageManager.shared.imageExists(at: path),
              let image = sourceView?.image ?? AIImageManager.shared.loadImage(from: path) else {
            BoneHUD.shared.show(status: "图片文件不存在或已被清理", showType: .error)
            return
        }
        let preview = BoneUIKit.BoneZoom.present(
            image: image, from: self, sourceGeometry: nil, sourceView: sourceView
        )
        Task { @MainActor [weak preview] in
            let fullImage = await AIImageManager.shared.loadDecodedImage(from: path)
            guard let preview, preview.superview != nil else { return }
            guard let fullImage else {
                preview.dismiss()
                BoneHUD.shared.show(status: "图片文件不存在或已被清理", showType: .error)
                return
            }
            preview.replacePreviewImage(fullImage)
        }''')


SITES = {ALBUM: album, SLIDER: slider, ZOOM: zoom}


def transform(host, rel, text):
    site = SITES.get(rel) if host == 'ParsingBook' else None
    text = umbrella_imports(text, pilot=site is not None)
    if site:
        return site(text)
    if host == 'ParsingBook' and rel in LEGACY_GEOMETRY:
        return geometry_type(text)
    return text


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('run', type=Path)
    run = parser.parse_args().run.resolve(strict=True)
    evidence = run / 'evidence'
    inputs = json.loads((evidence / 'inputs.json').read_text())
    for host in HOSTS:
        root = run / 'hosts' / host
        original = Path(inputs['hosts'][host]).resolve(strict=True)
        baseline = json.loads((evidence / (host + '-sources.before.json')).read_text())
        changes = []
        for rel, digest in baseline.items():
            if not rel.endswith('.swift'):
                continue
            path = staged_file(root, original, rel)
            if sha(path) != digest:
                raise SystemExit(f'Expected an untouched validation copy of {rel}')
            before = path.read_bytes().decode()
            after = transform(host, rel, before)
            if after != before:
                changes.append((path, rel, before, after))
        diff = []
        hashes = {}
        for path, rel, before, after in changes:
            path.write_bytes(after.encode())
            hashes[rel] = sha(path)
            diff.extend(difflib.unified_diff(before.splitlines(True), after.splitlines(True), 'a/' + rel, 'b/' + rel))
        dump(evidence / (host + '-swift.json'), hashes)
        (evidence / (host + '-sites.diff')).write_text(''.join(diff))
        print(f'{host}: migrated {len(changes)} Swift files under {root}')


if __name__ == '__main__':
    main()
