"""Exercise the actual browser mixer using generated tones and local-only video."""
import base64
import functools
import hashlib
import http.server
import json
from pathlib import Path
import subprocess
import sys
import tempfile
import threading

import numpy as np
from playwright.sync_api import sync_playwright

ROOT = Path(__file__).resolve().parents[1]
WEB = ROOT / 'mobile/web'


class Handler(http.server.SimpleHTTPRequestHandler):
    def log_message(self, *args):
        pass


def run(*args):
    return subprocess.check_output([str(x) for x in args])


def ffmpeg(*args):
    return run('ffmpeg', '-v', 'error', '-nostdin', '-y', *args)


def video_hash(file):
    return hashlib.sha256(ffmpeg('-i', file, '-map', '0:v:0', '-c:v', 'copy', '-f', 'h264', '-')).digest()


def generate(folder):
    ffmpeg('-f', 'lavfi', '-i', 'testsrc2=size=144x256:rate=24:duration=6',
           '-f', 'lavfi', '-i', 'sine=frequency=350:duration=6:sample_rate=48000',
           '-c:v', 'libx264', '-c:a', 'aac', '-ac', '1', folder / 'clip.mp4')
    ffmpeg('-i', folder / 'clip.mp4', '-an', '-c:v', 'copy', folder / 'silent.mp4')
    for variant in ['clip', 'silent']:
        ffmpeg('-display_rotation:v:0', '90', '-i', folder / (variant + '.mp4'),
               '-c', 'copy', '-metadata', 'location=+00.0000+000.0000/', folder / (variant + '.mov'))
    ffmpeg('-i', folder / 'clip.mp4', '-c:v', 'copy', '-c:a', 'pcm_s16le', folder / 'pcm.mov')
    ffmpeg('-f', 'lavfi', '-i', 'sine=frequency=750:duration=1',
           '-f', 'lavfi', '-i', 'sine=frequency=1250:duration=1',
           '-filter_complex', '[0:a][1:a]concat=n=2:v=0:a=1', '-ac', '2', folder / 'tone.wav')
    for ext in ['m4a', 'aac', 'mp3']:
        ffmpeg('-i', folder / 'tone.wav', '-ar', '48000', folder / ('tone.' + ext))


def verify(src, dest, mode):
    assert video_hash(src) == video_hash(dest), 'video changed during mix'
    streams = json.loads(run('ffprobe', '-v', 'error', '-show_entries',
                            'stream=codec_name,duration,channels', '-of', 'json', dest))['streams']
    assert [s['codec_name'] for s in streams] == ['h264', 'aac']
    assert streams[1]['channels'] == 2 and all(abs(float(s['duration']) - 6) < .06 for s in streams)
    pcm = np.frombuffer(ffmpeg('-i', dest, '-vn', '-f', 'f32le', '-ac', '1', '-ar', '12000', '-'), '<f4')
    frames = pcm[:72000].reshape(-1, 1200)
    peaks = np.abs(np.fft.rfft(frames * np.hanning(1200), axis=1)) * 4 / 1200
    if mode == 'silent':
        assert np.std(pcm) > .02
        return
    # Skip the transition itself (AAC frame delay varies by platform).
    centers = np.array([5, 15, 25, 35, 45, 55])
    mic, intro, tail = peaks[centers][:, [35, 75, 125]].T
    if mode == 'muted':
        assert mic.max() < .001 and intro[::2].min() > .03 and tail[1::2].min() > .03
    elif mode == 'mic':
        assert mic.min() > .03 and max(intro.max(), tail.max()) < .001
    else:
        assert mic.min() > .03 and intro.max() < .002 and tail.min() > .03, (mic, intro, tail)


def check_mov(engine, page, folder):
    for variant in ['clip', 'silent', 'pcm']:
        src = folder / (variant + '.mov')
        page.locator('input').set_input_files(src)
        encoded = page.evaluate('''async () => {
            const {movToMp4} = await import('/clip-mix.js');
            const bytes = new Uint8Array(await document.querySelector('input').files[0].arrayBuffer());
            try {
                const video = await movToMp4(bytes);
                let text = '';
                for (let i = 0; i < video.length; i += 8192) {
                    text += String.fromCharCode(...video.subarray(i, i + 8192));
                }
                return btoa(text);
            } catch (e) { if (e.message === 'codec') return null; throw e; }
        }''')
        if variant == 'pcm':
            assert encoded is None, 'unsupported audio must not be discarded silently'
        else:
            dest = folder / ('rewrapped-' + variant + '.mp4')
            dest.write_bytes(base64.b64decode(encoded))
            assert video_hash(src) == video_hash(dest)
            info = json.loads(run('ffprobe', '-v', 'error', '-show_streams', '-show_format', '-of', 'json', dest))
            assert info['format']['tags']['major_brand'].strip() != 'qt'
            assert not any('location' in k for k in info['format']['tags'])
            assert info['streams'][0]['side_data_list'][0]['rotation'] == 90
            assert len(info['streams']) == (2 if variant == 'clip' else 1)
            if variant == 'clip':
                def audio(path):
                    return ffmpeg('-i', path, '-vn', '-c:a', 'copy', '-f', 'adts', '-')
                assert audio(src) == audio(dest)
        print('PASS', engine, 'mov', variant, flush=True)


def check(engine, browser, url, folder):
    page = browser.new_page()
    errors = []
    page.on('console', lambda msg: errors.append(msg.text) if msg.type == 'error' else None)
    page.on('pageerror', lambda error: errors.append(str(error)))
    page.route('**/favicon.ico', lambda r: r.fulfill(status=204))
    page.goto(url + '/manifest.json')
    page.evaluate('''() => { document.body.innerHTML = '<input type=file multiple>'; }''')
    check_mov(engine, page, folder)
    cases = [(ext, folder / ('tone.' + ext), 1000, .5, .75) for ext in ['wav', 'm4a', 'aac', 'mp3']]
    cases += [('silent', ROOT / 'mobile/assets/music/bat-nhip.mp3', 15484, .65, .55),
              ('rotated', folder / 'tone.wav', 1000, .5, .75),
              ('muted', folder / 'tone.wav', 0, 0, .75), ('mic', folder / 'tone.wav', 0, .5, 0)]
    for mode, track, start, mic, bed in cases:
        src = folder / ('silent.mp4' if mode == 'silent' else 'clip.mp4')
        if mode == 'rotated':
            src = folder / 'rewrapped-clip.mp4'
        page.locator('input').set_input_files([src, track])
        duration, encoded = page.evaluate('''async (values) => {
            const {inspect, mix} = await import('/clip-mix.js');
            const [clip, track] = await Promise.all(Array.from(document.querySelector('input').files,
                async file => new Uint8Array(await file.arrayBuffer())));
            const duration = await inspect(track);
            const result = await mix(clip, track, ...values);
            let text = '';
            for (let i = 0; i < result.length; i += 8192) {
                text += String.fromCharCode(...result.subarray(i, i + 8192));
            }
            return [duration, btoa(text)];
        }''', [start, mic, bed])
        assert abs(duration - (30968 if mode == 'silent' else 2000)) < 100, duration
        dest = folder / 'result.mp4'
        dest.write_bytes(base64.b64decode(encoded))
        verify(src, dest, mode)
        if mode == 'rotated':
            info = json.loads(run('ffprobe', '-v', 'error', '-show_streams', '-of', 'json', dest))
            assert info['streams'][0]['side_data_list'][0]['rotation'] == 90
        print('PASS', engine, mode, duration, 'ms', flush=True)
    assert not errors, errors
    browser.close()


def main():
    handler = functools.partial(Handler, directory=str(WEB))
    with http.server.ThreadingHTTPServer(('127.0.0.1', 0), handler) as server, tempfile.TemporaryDirectory() as tmp:
        threading.Thread(target=server.serve_forever, daemon=True).start()
        folder = Path(tmp)
        generate(folder)
        try:
            with sync_playwright() as p:
                for engine in sys.argv[1:] or ['chromium', 'webkit']:
                    browser = p.chromium.launch(channel='chrome') if engine == 'chrome' else getattr(p, engine).launch()
                    check(engine, browser, f'http://127.0.0.1:{server.server_port}', folder)
        finally:
            server.shutdown()


if __name__ == '__main__':
    main()
