// Local copies from the locked npm dependencies. No third-party scripts are fetched at runtime.
const { readFileSync, writeFileSync, mkdirSync } = require('node:fs');
const { join } = require('node:path');
const dir = join(__dirname, '../mobile/web/audio-lib');
mkdirSync(dir, { recursive: true });
const read = (pkg, file) => readFileSync(join(__dirname, 'node_modules', pkg, file), 'utf8');
const write = (file, data) => writeFileSync(join(dir, file), data);
const aac = '@mediabunny/aac-encoder';
// Only these browser-safe routines are needed. Strip the Node CLI and file helpers.
require('esbuild').build({
  stdin: { resolveDir: __dirname, contents:
    'export {isWav,decodeWav,resampleAudio} from "@ts-audio/core";' +
    'export {isMp3,decodeMp3File} from "@ts-audio/mp3";' +
    'export {createAacDecoder} from "@ts-audio/aac";' },
  bundle: true, minify: true, format: 'esm', target: 'es2020', write: false,
  plugins: [{ name: 'exclude-node', setup(build) {
    build.onResolve({filter: /^node:/}, args => ({path: args.path, namespace: 'server', sideEffects: false}));
    build.onLoad({filter: /.*/, namespace: 'server'}, () => ({
      contents: 'throw new Error("Only in-memory audio is supported in the browser");',
      loader: 'js',
    }));
  } }],
}).then(({outputFiles}) => {
  const js = outputFiles[0].text;
  if (js.includes('node:')) throw Error('Unexpected server-only dependency in audio decoder');
  write('decode.js', js);
}).catch(error => { console.error(error); process.exitCode = 1; });
write('mediabunny.js', read('mediabunny', 'dist/bundles/mediabunny.min.mjs'));
write('aac.js', read(aac, 'dist/bundles/mediabunny-aac-encoder.min.mjs')
  .replaceAll('from"mediabunny"', 'from"./mediabunny.js"'));
write('licenses.txt', [
  '@ts-audio/core, @ts-audio/mp3 and @ts-audio/aac 0.3.0. Select decoder exports bundled by esbuild.',
  'https://github.com/stacksjs/ts-audio', read('@ts-audio/core', 'LICENSE.md'),
  'Huffman codebooks and scale factor tables derived from PacketVideo MP3 and AAC decoders.',
  'Copyright PacketVideo. Licensed under the Apache License, Version 2.0.',
  readFileSync(join(__dirname, 'Apache-2.0.txt'), 'utf8'),
  'Mediabunny and @mediabunny/aac-encoder 1.66.8 by Vanilagy and contributors. MPL 2.0.',
  'Source https://registry.npmjs.org/mediabunny/-/mediabunny-1.66.8.tgz',
  'Source https://registry.npmjs.org/@mediabunny/aac-encoder/-/aac-encoder-1.66.8.tgz',
  'aac.js uses relative module imports. See tools/web-audio.cjs for the exact change.',
  read('mediabunny', 'LICENSE'),
  'Optional FFmpeg AAC encoder under LGPL 2.1+. Source, configuration and relinking instructions below.',
  'https://github.com/FFmpeg/FFmpeg/archive/60a2818f76dcd1fee3155b1791304af104a0fc1b.tar.gz',
  read(aac, 'README.md'), read(aac, 'licenses/ffmpeg/COPYING.LGPLv2.1')
].join('\n\n'));
