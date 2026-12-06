"""Separate scoped Instruments pass. A schema in the TOC alone is not a measurement."""
from pathlib import Path
import subprocess
import uuid
import xml.etree.ElementTree as ET

from summarize import CASES


class Unavailable(Exception):
    pass


def trace_command(work, *args, limit=90):
    try:
        r = subprocess.run(['xcrun', 'xctrace', *map(str, args)], cwd=work, capture_output=True, timeout=limit)
    except subprocess.TimeoutExpired:
        raise Unavailable('the scoped Instruments command timed out') from None
    with (work / 'instruments-private.log').open('ab') as f:
        f.write(r.stdout + r.stderr + b'\n')
    combined = (r.stdout + r.stderr).decode(errors='replace')
    if r.returncode or 'Recording failed' in combined:
        reason = combined.lower()
        if 'hitches is not supported on this platform' in reason:
            raise Unavailable('xctrace reported: Hitches is not supported on this platform')
        if 'simulator' in reason and any(x in reason for x in ('unsupported', 'not supported', 'cannot record', 'unavailable', 'not available')):
            raise Unavailable('Instruments rejected the requested instrument on this simulator')
        if 'locked' in reason:
            raise Unavailable('the device was locked when Instruments requested the scoped launch')
        if 'permission' in reason or 'authorized' in reason:
            raise Unavailable('Instruments lacked permission to record the scoped target')
        raise Unavailable('the scoped xctrace record/export command failed (private tool log retained)')
    return r.stdout


def table(work, trace, schema):
    query = f'/trace-toc/run[@number="1"]/data/table[@schema="{schema}"]'
    doc = ET.fromstring(trace_command(work, 'export', '--input', trace, '--xpath', query))
    rows = []
    # Export writes dictionary-compressed values as id/ref nodes. Resolve before inspecting columns.
    ids = {e.get('id'): e for e in doc.iter() if e.get('id')}
    for node in doc.findall('.//node'):
        cols = [c.findtext('mnemonic') or c.get('mnemonic') for c in node.findall('./schema/col')]
        for row in node.findall('row'):
            fields = [ids.get(v.get('ref'), v) for v in row]
            if len(cols) != len(fields):
                raise Unavailable('the exported Instruments column schema could not be verified')
            rows.append(dict(zip(cols, fields)))
    return rows


def text(node):
    return (node.get('fmt') or '') + ' ' + ''.join(node.itertext()) if node is not None else ''


def time_ns(row, name):
    try:
        return int(row[name].text)
    except (KeyError, TypeError, ValueError):
        raise Unavailable('trace timestamps could not be matched to the workload interval') from None


def capture(destination, bundle, impl, case):
    work = destination.work
    trace = work / f'ca-{case}-{impl}.trace'
    token = str(uuid.uuid4()).upper()
    target = str(Path(destination.simctl('get_app_container', destination.device, bundle, 'app').decode().strip()) / 'ControlsProbe') if destination.sim else bundle
    trace_command(work, 'record', '--template', 'Animation Hitches', '--instrument', 'Points of Interest',
                  '--device', destination.device, '--no-prompt', '--time-limit', '145s' if case == 'zoom' else '45s', '--output', trace,
                  '--launch', '--', target, 'series', impl, case, '0', token, limit=220)
    toc = ET.fromstring(trace_command(work, 'export', '--input', trace, '--toc'))
    schemas = {node.get('schema', '') for node in toc.findall('.//table')}
    needed = {'hitches-summary', 'hitches-ca-commit-interval'}
    if not needed <= schemas:
        raise Unavailable('the trace did not export both the Apple hitch summary and app commit tables')
    signpost = next((s for s in ('os-signpost-interval', 'points-of-interest') if s in schemas), None)
    if not signpost:
        raise Unavailable('the trace did not export workload interval signposts')
    windows = [row for row in table(work, trace, signpost)
               if any('MeasuredWorkload' in text(v) for v in row.values())
               and any('ControlsProbe' in text(v) for v in row.values())]
    if len(windows) != 6:
        raise Unavailable('the six completed workload intervals could not be isolated in the trace')
    commits = [time_ns(row, 'start') for row in table(work, trace, 'hitches-ca-commit-interval')
               if 'ControlsProbe' in text(row.get('process'))]
    hitches = [time_ns(row, 'start') for row in table(work, trace, 'hitches-summary')]
    counts = {}
    for index, window in enumerate(sorted(windows, key=lambda row: time_ns(row, 'start'))):
        start = time_ns(window, 'start')
        end = start + time_ns(window, 'duration')
        if not any(start <= t < end for t in commits):
            raise Unavailable('no live Core Animation commits for the probe were exported inside a measured interval')
        if index:
            counts[f'{case}-{impl}-{index}'] = sum(start <= t < end for t in hitches)
    return counts


def diagnose(destination, bundle):
    counts = {}
    detail = {'template': 'Animation Hitches', 'target': 'dedicated probe', 'templateListed': False,
              'recordAttempted': False, 'status': 'unavailable'}
    try:
        detail['templateListed'] = 'Animation Hitches' in trace_command(destination.work, 'list', 'templates').decode()
        if not detail['templateListed']:
            raise Unavailable('the installed Xcode did not list the Animation Hitches template')
        detail['recordAttempted'] = True
        for i, case in enumerate(CASES):
            impls = ('original', 'extracted') if i % 2 == 0 else ('extracted', 'original')
            for impl in impls:
                counts.update(capture(destination, bundle, impl, case))
        detail.update(status='measured', counts=counts, detail='Apple display hitches beginning inside the foreground workload signposts, separate profiled five-round pass')
    except (Unavailable, ET.ParseError, RuntimeError) as exc:
        detail['detail'] = str(exc)
        detail['completedProfiledCases'] = len(counts)
    return detail
