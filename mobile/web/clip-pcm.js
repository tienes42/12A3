// Fallback for browsers without Web Audio or a decoder for the selected format.
// Keep CPU-heavy decoding off the Flutter UI thread. No media is sent over the network.
import { Input, BufferSource, MP4, QTFF, ADTS, EncodedPacketSink } from './audio-lib/mediabunny.js';
import { isWav, decodeWav, resampleAudio, isMp3, decodeMp3File, createAacDecoder } from './audio-lib/decode.js';

async function aac(bytes, from, duration, optional) {
  const input = new Input({ formats: [MP4, QTFF, ADTS], source: new BufferSource(bytes) });
  try {
    const track = await input.getPrimaryAudioTrack();
    if (!track && optional) return null;
    if (!track || await track.getCodec() !== 'aac') throw Error('codec');
    const config = await track.getDecoderConfig();
    if (!config || config.numberOfChannels > 2 ||
        config.sampleRate < 7350 || config.sampleRate > 96000) throw Error('audio');
    const decoder = createAacDecoder({ type: 'audio', id: 1, index: 0, codec: 'aac',
      // Raw ADTS carries the configuration on every packet instead of the MP4 track.
      codecDescription: config.description ? new Uint8Array(config.description) : undefined,
      sampleRate: config.sampleRate, channels: config.numberOfChannels });
    // Honour the edit list and leading encoder delay. Only allocate enough for the clip.
    const end = Math.min(await track.computeDuration(), from + duration);
    let sampleRate, channels;
    if (end <= from) return null;
    const sink = new EncodedPacketSink(track);
    for await (const packet of sink.packets()) {
      if (packet.timestamp >= end) break;
      if (packet.timestamp + packet.duration < from - .1) continue;
      const block = decoder.decode({ data: packet.data, timestamp: packet.timestamp,
        duration: packet.duration, isKeyframe: true, trackId: 1 });
      if (!block) continue;
      if (!channels) {
        sampleRate = block.sampleRate;
        if (!(sampleRate > 0 && sampleRate <= 96000) || block.channels.length > 2) throw Error('audio');
        channels = block.channels.map(() => new Float32Array(Math.round((end - from) * sampleRate)));
      }
      const position = Math.round((packet.timestamp - from) * sampleRate);
      for (let i = 0; i < channels.length; i++) {
        const src = block.channels[i];
        const first = Math.max(0, -position);
        const last = Math.min(src.length, channels[i].length - position);
        if (last > first) channels[i].set(src.subarray(first, last), position + first);
      }
    }
    if (!channels) throw Error('empty');
    return { channels, sampleRate };
  } finally { input.dispose(); }
}

async function background(bytes, offset, duration) {
  let pcm;
  if (isWav(bytes)) pcm = decodeWav(bytes);
  else if (isMp3(bytes)) pcm = decodeMp3File(bytes, { maxDurationSeconds: 302 });
  else return aac(bytes, offset, duration, false);
  const first = Math.round(offset * pcm.sampleRate);
  const last = first + Math.ceil(duration * pcm.sampleRate);
  return { sampleRate: pcm.sampleRate, channels: pcm.channels.map(c => c.subarray(first, last)) };
}

self.onmessage = async ({ data }) => {
  try {
    const {clip, music, offset, zero, duration, original, bed, rate} = data;
    const count = Math.ceil(duration * rate);
    const output = new Float32Array(2 * count);
    function add(pcm, gain, repeat) {
      if (!pcm || !pcm.channels[0]?.length) {
        if (repeat) throw Error('no music');
        return;
      }
      const planes = pcm.sampleRate === rate ? pcm.channels : resampleAudio(pcm.channels, pcm.sampleRate, rate);
      for (let c = 0; c < 2; c++) {
        const source = planes[c] || planes[0];
        const n = repeat ? count : Math.min(count, source.length);
        for (let i = 0; i < n; i++) output[c * count + i] += source[i % source.length] * gain;
      }
    }
    if (bed > 0) add(await background(music, offset, duration), bed, true);
    if (original > 0) add(await aac(clip, zero, duration, true), original, false);
    self.postMessage(output, [output.buffer]);
  } catch (error) { self.postMessage({error: String(error)}); }
};
