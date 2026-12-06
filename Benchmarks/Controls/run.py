#!/usr/bin/env python3
"""Run on exactly one destination. Raw tool logs and trace files stay in --work."""
import argparse
from datetime import datetime, timezone
import json
import os
from pathlib import Path
import plistlib
import shutil
import subprocess
import time
import sys
import uuid

sys.dont_write_bytecode = True
from build import compile_app, dump, make_spec, stage

CASES = ('tabs', 'slide', 'stepper', 'toggle', 'zoom')
BUNDLE = 'org.bonekit.controlbench.v1'


class Destination:
    def __init__(self, mode, device, work):
        self.sim = mode == 'simulator'
        self.device = device
        self.work = work
        self.private = work / 'device-private.log'
        self.sim_documents = None
        self.simctl_path = subprocess.check_output(['xcrun', '--find', 'simctl']).decode().strip() if self.sim else None

    def command(self, args, timeout=45):
        try:
            p = subprocess.run(args, capture_output=True, timeout=timeout)
        except subprocess.TimeoutExpired as exc:
            with self.private.open('ab') as f:
                f.write((exc.stdout or b'') + (exc.stderr or b''))
            raise RuntimeError('Destination timed out. No launch retry.') from None
        with self.private.open('ab') as f:
            f.write(p.stdout + p.stderr + b'\n')
        if p.returncode:
            txt = (p.stdout + p.stderr).decode(errors='replace').lower()
            if any(s in txt for s in ('locked', 'lock screen', 'passcode')):
                raise RuntimeError('Destination rejected the request while locked. No launch retry.')
            raise RuntimeError('Destination command failed. See device-private.log in --work.')
        return p.stdout

    def dc(self, words, *args, timeout=45):
        return self.command(['xcrun', 'devicectl', 'device', *words.split(), '-d', self.device,
                             '-t', str(timeout-3), *map(str, args)], timeout=timeout)

    def simctl(self, *args, timeout=150):
        return self.command([self.simctl_path, *map(str, args)], timeout=timeout)

    def info(self, words, *args):
        f = self.work / 'query-private.json'
        self.dc('info ' + words, '-q', '-j', f, *args)
        return json.loads(f.read_text())['result']

    def metadata(self):
        if self.sim:
            devices = json.loads(self.simctl('list', 'devices', 'booted', '-j'))['devices']
            for runtime, items in devices.items():
                for item in items:
                    if item['udid'].lower() == self.device.lower():
                        return {'device': item['deviceTypeIdentifier'].split('.')[-1].replace('-', ' '),
                                'runtime': runtime.split('.')[-1], 'destination': 'simulator'}
            raise RuntimeError('Selected simulator is not booted.')
        state = self.info('lockState')
        if state.get('passcodeRequired') is not False or not state.get('unlockedSinceBoot'):
            raise RuntimeError('Device reports a passcode requirement. No install or launch attempted.')
        d = self.info('details')
        return {'device': d['hardwareProperties']['marketingName'], 'runtime': 'iOS ' + d['deviceProperties']['osVersionNumber'],
                'destination': 'physical', 'ddiServicesAvailable': d['deviceProperties'].get('ddiServicesAvailable')}

    def installed(self):
        if self.sim:
            apps = self.simctl('listapps', self.device)
            binary = subprocess.check_output(['plutil', '-convert', 'binary1', '-o', '-', '--', '-'], input=apps)
            return BUNDLE in plistlib.loads(binary)
        return bool(self.info('apps', '--bundle-id', BUNDLE)['apps'])

    def install(self, app):
        if self.installed():
            raise RuntimeError('Probe bundle already installed. Refusing to replace it.')
        if self.sim:
            try:
                self.simctl('install', self.device, app, timeout=180)
            except RuntimeError:
                # CoreSimulator can commit an installation after the CLI has timed out.
                if not self.installed() or not self.matches_sim_build(app):
                    raise
        else:
            self.dc('install app', app, timeout=120)

    def matches_sim_build(self, app):
        installed = Path(self.simctl('get_app_container', self.device, BUNDLE, 'app').decode().strip())
        name = plistlib.loads((app / 'Info.plist').read_bytes())['CFBundleExecutable']
        return (app / name).read_bytes() == (installed / name).read_bytes()

    def uninstall(self):
        if self.sim:
            self.simctl('uninstall', self.device, BUNDLE)
        else:
            self.dc('uninstall app', BUNDLE)
        if self.installed():
            raise RuntimeError('Could not verify probe removal.')

    def collect(self, implementation, case, raw):
        token = str(uuid.uuid4()).upper()
        args = ['series', implementation, case, '0', token]
        if self.sim:
            if self.sim_documents is None:
                self.sim_documents = Path(self.simctl('get_app_container', self.device, BUNDLE, 'data').decode().strip()) / 'Documents'
            container = self.sim_documents
            # SpringBoard may briefly retain the process handle from the preceding series.
            # Restart only the dedicated simulator probe; the physical path never retries a launch.
            for attempt in range(2):
                try:
                    self.simctl('launch', '--terminate-running-process', self.device, BUNDLE, *args, timeout=180)
                    break
                except RuntimeError:
                    until = time.monotonic() + 24
                    while not any(container.glob(token + '-*.json')) and time.monotonic() < until:
                        time.sleep(.5)
                    if any(container.glob(token + '-*.json')):
                        break
                    if attempt == 1:
                        raise
            deadline = time.monotonic() + 230
            while not (container / (token + '-5.json')).exists() and time.monotonic() < deadline:
                time.sleep(.25)
            if not (container / (token + '-5.json')).exists():
                raise RuntimeError('Simulator did not finish the full foreground series.')
        else:
            log = self.dc('process launch', '--console', BUNDLE, *args, timeout=230)
            if ('PROBE_FINISHED ' + token).encode() not in log:
                raise RuntimeError('Probe did not confirm the completed foreground series.')
        for r in range(6):
            filename = f'{token}-{r}.json'
            dest = raw / f'{case}-{implementation}-{r}.json'
            if self.sim:
                shutil.copyfile(container / filename, dest)
            else:
                self.dc('copy from', '--domain-type', 'appDataContainer', '--domain-identifier', BUNDLE,
                        '--source', 'Documents/' + filename, '--destination', dest)
            record = json.loads(dest.read_text())
            if (record['implementation'], record['scenario'], record['round'], record['simulator']) != (
                    implementation, case, r, self.sim):
                raise RuntimeError('Probe returned a result for another workload or destination.')
            if record['verifiedOperations'] != (20 if case == 'zoom' else 1000):
                raise RuntimeError('Incomplete workload.')


def run_series(destination, out, trace):
    for i, case in enumerate(CASES):
        impls = ('original', 'extracted') if i % 2 == 0 else ('extracted', 'original')
        for impl in impls:
            print(f'{case} {impl}: warmup and rounds 1–5', flush=True)
            destination.collect(impl, case, out / 'rounds')
    if trace:
        from trace_probe import diagnose
        dump(out / 'instruments.json', diagnose(destination, BUNDLE))


def main():
    p = argparse.ArgumentParser(description=__doc__)
    p.add_argument('--mode', choices=['device', 'simulator'], required=True)
    p.add_argument('--device', required=True, help='Physical UDID or booted simulator identifier')
    p.add_argument('--book', required=True, type=Path, help='ParsingBook repository')
    p.add_argument('--kit', required=True, type=Path, help='BoneUIKit repository')
    p.add_argument('--work', required=True, type=Path, help='New private staging directory')
    p.add_argument('--output', required=True, type=Path, help='New portable evidence directory')
    p.add_argument('--trace', action='store_true', help='Attempt a separate scoped Animation Hitches recording after the comparison')
    args = p.parse_args()
    work, out = args.work.resolve(), args.output.resolve()
    inputs = [args.book.resolve(), args.kit.resolve()]
    if any(root == dst or root in dst.parents for root in inputs for dst in (work, out)):
        raise RuntimeError('Use output and work paths outside the input repositories.')
    if work == out or work in out.parents or out in work.parents:
        raise RuntimeError('Keep private work and portable evidence in separate directories.')
    work.mkdir(mode=0o700, parents=True, exist_ok=False)
    out.mkdir(parents=True, exist_ok=False)
    raw = out / 'rounds'
    raw.mkdir()
    destination = Destination(args.mode, args.device, work)
    meta = destination.metadata()
    meta['startedUTC'] = datetime.now(timezone.utc).isoformat()
    meta['hostLoadAverageAtStart'] = list(os.getloadavg())
    meta.update(stage(work, inputs[0], inputs[1]))
    dump(out / 'environment.json', meta)
    make_spec(work, BUNDLE)
    app = compile_app(work, args.device, args.mode, BUNDLE)
    destination.install(app)
    try:
        run_series(destination, out, args.trace)
    finally:
        destination.uninstall()
        meta['probeRemovalVerified'] = True
        dump(out / 'environment.json', meta)
    from summarize import summarize
    summarize(out)


if __name__ == '__main__':
    try:
        main()
    except (OSError, RuntimeError, ValueError) as exc:
        print(str(exc), file=sys.stderr)
        sys.exit(1)
