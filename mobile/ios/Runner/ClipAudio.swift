import AVFoundation
import Flutter
import Foundation

/// Only handles files copied into this app's disposable clip directories.
/// Export AAC first, then mux it with the original video to preserve size and rotation.
enum ClipAudio {
  private enum Failure: Error { case invalid, export }

  static func handle(_ call: FlutterMethodCall, result: @escaping FlutterResult) {
    guard let args = call.arguments as? [String: Any] else {
      result(FlutterError(code: "media", message: nil, details: nil))
      return
    }
    Task { @MainActor in
      do {
        switch call.method {
        case "inspect":
          let file = try input(args["path"], maxBytes: 16 * 1024 * 1024)
          let asset = AVURLAsset(url: file)
          guard let audio = try await asset.loadTracks(withMediaType: .audio).first else {
            throw Failure.invalid
          }
          let range = try await audio.load(.timeRange)
          let seconds = range.duration.seconds
          guard seconds.isFinite, seconds > 0, seconds <= 301 else { throw Failure.invalid }
          result(Int((seconds * 1000).rounded()))
        case "mix":
          let video = try input(args["video"], maxBytes: 4_718_592)
          let music = try input(args["music"], maxBytes: 16 * 1024 * 1024)
          guard video.deletingLastPathComponent() == music.deletingLastPathComponent(),
            let start = args["startMs"] as? Int, (0...299_000).contains(start),
            let original = args["original"] as? NSNumber, (0...1).contains(original.doubleValue),
            let bed = args["bed"] as? NSNumber, (0...1).contains(bed.doubleValue)
          else { throw Failure.invalid }
          try await mix(video: video, music: music, startMs: start, original: original.floatValue,
                        bed: bed.floatValue)
          result(nil)
        default:
          result(FlutterMethodNotImplemented)
        }
      } catch {
        result(FlutterError(code: "media", message: nil, details: nil))
      }
    }
  }

  private static func input(_ value: Any?, maxBytes: Int) throws -> URL {
    guard let path = value as? String,
          let cache = FileManager.default.urls(for: .cachesDirectory, in: .userDomainMask).first
    else { throw Failure.invalid }
    let file = URL(fileURLWithPath: path).resolvingSymlinksInPath()
    let folder = file.deletingLastPathComponent()
    let info = try file.resourceValues(forKeys: [.fileSizeKey, .isRegularFileKey])
    guard folder.deletingLastPathComponent().path == cache.resolvingSymlinksInPath().path,
          folder.lastPathComponent.hasPrefix("a3-clip-"), info.isRegularFile == true,
          let size = info.fileSize, (1...maxBytes).contains(size) else { throw Failure.invalid }
    return file
  }

  private static func export(_ asset: AVAsset, preset: String, type: AVFileType, to file: URL,
                             duration: CMTime, audioMix: AVAudioMix? = nil) async throws {
    guard let session = AVAssetExportSession(asset: asset, presetName: preset),
          session.supportedFileTypes.contains(type),
          !FileManager.default.fileExists(atPath: file.path) else { throw Failure.export }
    session.outputFileType = type
    session.outputURL = file
    session.timeRange = CMTimeRange(start: .zero, duration: duration)
    session.audioMix = audioMix
    session.shouldOptimizeForNetworkUse = true
    let timeout = DispatchWorkItem { session.cancelExport() }
    DispatchQueue.main.asyncAfter(deadline: .now() + 90, execute: timeout)
    defer { timeout.cancel() }
    await session.export()
    guard session.status == .completed else { throw Failure.export }
  }

  private static func mix(video: URL, music: URL, startMs: Int, original: Float, bed: Float) async throws {
    let source = AVURLAsset(url: video)
    let song = AVURLAsset(url: music, options: [AVURLAssetPreferPreciseDurationAndTimingKey: true])
    guard let picture = try await source.loadTracks(withMediaType: .video).first,
          let background = try await song.loadTracks(withMediaType: .audio).first else { throw Failure.invalid }
    let clip = try await picture.load(.timeRange)
    let musicRange = try await background.load(.timeRange)
    let duration = clip.duration
    let offset = CMTime(value: Int64(startMs), timescale: 1000)
    let length = musicRange.duration - offset
    guard duration.seconds > 0, duration.seconds <= 30.4,
          length.seconds >= 0.9, musicRange.duration.seconds <= 301 else { throw Failure.invalid }

    let sound = AVMutableComposition()
    let levels = AVMutableAudioMix()
    var parameters: [AVAudioMixInputParameters] = []
    func audioTrack(_ volume: Float) throws -> AVMutableCompositionTrack {
      guard let track = sound.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
      else { throw Failure.invalid }
      let level = AVMutableAudioMixInputParameters(track: track)
      level.setVolume(volume, at: .zero)
      parameters.append(level)
      return track
    }
    let loop = try audioTrack(bed)
    var cursor = CMTime.zero
    while cursor < duration {
      let take = CMTimeMinimum(length, duration - cursor)
      let segment = CMTimeRange(start: musicRange.start + offset, duration: take)
      try loop.insertTimeRange(segment, of: background, at: cursor)
      cursor = cursor + take
    }
    if original > 0, let mic = try await source.loadTracks(withMediaType: .audio).first {
      let available = try await mic.load(.timeRange)
      let overlap = CMTimeRangeGetIntersection(clip, otherRange: available)
      if overlap.duration.seconds > 0 {
        let micTrack = try audioTrack(original)
        try micTrack.insertTimeRange(overlap, of: mic, at: overlap.start - clip.start)
      }
    }
    levels.inputParameters = parameters
    let folder = video.deletingLastPathComponent()
    let soundtrack = folder.appendingPathComponent("mix.m4a")
    try await export(sound, preset: AVAssetExportPresetAppleM4A, type: .m4a, to: soundtrack,
                     duration: duration, audioMix: levels)

    let merged = AVMutableComposition()
    let aac = AVURLAsset(url: soundtrack)
    guard let encoded = try await aac.loadTracks(withMediaType: .audio).first,
          let visual = merged.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid),
          let audio = merged.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)
    else { throw Failure.export }
    try visual.insertTimeRange(clip, of: picture, at: .zero)
    visual.preferredTransform = try await picture.load(.preferredTransform)
    let range = try await encoded.load(.timeRange)
    let used = CMTimeRange(start: range.start, duration: CMTimeMinimum(duration, range.duration))
    try audio.insertTimeRange(used, of: encoded, at: .zero)
    try await export(merged, preset: AVAssetExportPresetPassthrough, type: .mp4,
                     to: folder.appendingPathComponent("mix.mp4"), duration: duration)
  }
}
