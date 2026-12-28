// Audio is decoded locally and mixed at a fixed sample rate. Keep the original
// video packets and orientation so Safari never needs to encode video.
import {
  Input, BufferSource, MP4, QTFF, MP3, WAVE, ADTS, EncodedPacketSink,
  EncodedVideoPacketSource, EncodedAudioPacketSource, AudioSample, AudioSampleSource,
  Output, BufferTarget, Mp4OutputFormat, canEncodeAudio,
} from './audio-lib/mediabunny.js';

function output() {
  return new Output({ format: new Mp4OutputFormat({fastStart: 'in-memory'}), target: new BufferTarget() });
}

export async function inspect(bytes) {
  const input = new Input({formats: [MP3, MP4, QTFF, WAVE, ADTS], source: new BufferSource(bytes)});
  try {
    const track = await input.getPrimaryAudioTrack();
    if (!track || await track.getNumberOfChannels() > 2 || await track.getSampleRate() > 96000) throw Error('audio');
    // Negative timestamps represent priming samples rather than playable time.
    return Math.round(1000 * (await track.computeDuration() - Math.max(0, await track.getFirstTimestamp())));
  } finally { input.dispose(); }
}

async function copyPackets(track, stream, zero) {
  const config = await track.getDecoderConfig();
  if (!config) throw Error('codec');
  let first = true;
  for await (const packet of new EncodedPacketSink(track).packets()) {
    await stream.add(packet.clone({timestamp: packet.timestamp - zero}), first ? {decoderConfig: config} : undefined);
    first = false;
  }
  if (first) throw Error('empty');
  stream.close();
}

// iPhone cameras can supply QuickTime files. Rewrap compatible tracks in an
// MP4 for the feed without transcoding, rotating the picture or copying GPS.
export async function movToMp4(bytes) {
  const input = new Input({formats: [QTFF, MP4], source: new BufferSource(bytes)});
  const out = output();
  try {
    const video = await input.getPrimaryVideoTrack();
    const mic = await input.getPrimaryAudioTrack();
    const codec = await video?.getCodec();
    if (!['avc', 'hevc'].includes(codec) || (mic && await mic.getCodec() !== 'aac')) {
      throw Error('codec');
    }
    const zero = await video.getFirstTimestamp();
    const v = new EncodedVideoPacketSource(codec);
    out.addVideoTrack(v, {transformationMatrix: await video.getTransformationMatrix()});
    const a = mic ? new EncodedAudioPacketSource('aac') : null;
    if (a) out.addAudioTrack(a);
    await out.start();
    await Promise.all([copyPackets(video, v, zero), mic && copyPackets(mic, a, zero)]);
    await out.finalize();
    return new Uint8Array(out.target.buffer);
  } catch (error) {
    if (out.state === 'started') await out.cancel().catch(() => {});
    throw error;
  } finally { input.dispose(); }
}

async function decodeOriginal(track, audio, zero, gain) {
  // An audio-only M4A also works on browsers that refuse decodeAudioData(video).
  const tmp = output();
  const stream = new EncodedAudioPacketSource(await track.getCodec());
  tmp.addAudioTrack(stream);
  const start = await track.getFirstTimestamp();
  await tmp.start();
  await copyPackets(track, stream, start);
  await tmp.finalize();
  const source = audio.createBufferSource();
  source.buffer = await audio.decodeAudioData(tmp.target.buffer);
  const level = audio.createGain();
  level.gain.value = gain;
  source.connect(level).connect(audio.destination);
  source.start(Math.max(0, start-zero), Math.max(0, zero-start));
}

async function nativeMix(input, {music, offset, duration, zero, original, bed, rate}) {
  const ctx = new OfflineAudioContext(2, Math.ceil(duration * rate), rate);
  if (bed > 0) {
    const bg = ctx.createBufferSource();
    bg.buffer = await ctx.decodeAudioData(music.slice().buffer);
    if (bg.buffer.duration <= offset) throw Error('start');
    bg.loop = true;
    bg.loopStart = offset;
    bg.loopEnd = bg.buffer.duration;
    const level = ctx.createGain();
    level.gain.value = bed;
    bg.connect(level).connect(ctx.destination);
    bg.start(0, offset);
  }
  const mic = await input.getPrimaryAudioTrack();
  if (mic && original > 0) await decodeOriginal(mic, ctx, zero, original);
  return AudioSample.fromAudioBuffer(await ctx.startRendering(), 0);
}

async function renderAudio(input, options) {
  if (typeof OfflineAudioContext !== 'undefined') {
    try { return await nativeMix(input, options); }
    catch { /* Some Web Audio implementations reject raw AAC or video soundtracks. */ }
  }
  const worker = new Worker(new URL('./clip-pcm.js', import.meta.url), {type: 'module'});
  let timeout;
  try {
    const data = await new Promise((resolve, reject) => {
      timeout = setTimeout(() => reject(Error('audio timeout')), 60000);
      worker.onmessage = ({data}) => data.error ? reject(Error(data.error)) : resolve(data);
      worker.onerror = e => { e.preventDefault(); reject(Error(e.message)); };
      worker.postMessage(options);
    });
    return [new AudioSample({format:'f32-planar', data, numberOfChannels:2,
      sampleRate:options.rate, timestamp:0})];
  } finally {
    clearTimeout(timeout);
    worker.terminate();
  }
}

export async function mix(clip, music, startMs, original, bed) {
  const input = new Input({formats:[MP4, QTFF], source:new BufferSource(clip)});
  const out = output();
  let samples;
  try {
    const video = await input.getPrimaryVideoTrack();
    const zero = await video.getFirstTimestamp();
    const duration = await video.computeDuration() - zero;
    if (!(duration > 0 && duration <= 30.4)) throw Error('duration');
    const rate = 44100;
    const offset = startMs / 1000;
    samples = await renderAudio(input, {clip, music, offset, original, bed, duration, rate, zero});
    const audioConfig = {numberOfChannels:2, sampleRate:rate, bitrate:96000};
    if (!(await canEncodeAudio('aac', audioConfig))) {
      (await import('./audio-lib/aac.js')).registerAacEncoder();
    }
    const a = new AudioSampleSource({codec:'aac', bitrate:audioConfig.bitrate});
    const v = new EncodedVideoPacketSource(await video.getCodec());
    out.addVideoTrack(v, {transformationMatrix: await video.getTransformationMatrix()});
    out.addAudioTrack(a);
    await out.start();
    async function addAudio() {
      for (const sample of samples) await a.add(sample);
      a.close();
    }
    await Promise.all([copyPackets(video, v, zero), addAudio()]);
    await out.finalize();
    return new Uint8Array(out.target.buffer);
  } catch (err) {
    if (out.state === 'started') await out.cancel().catch(() => {});
    throw err;
  } finally {
    for (const sample of samples ?? []) sample.close();
    input.dispose();
  }
}
