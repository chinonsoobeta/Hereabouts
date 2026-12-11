import AVFoundation
// Puts the rendered video and the soundtrack together without re-encoding: swift mux.swift <video.mp4> <audio.m4a> <out.mp4>
let v = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[1]))
let a = AVURLAsset(url: URL(fileURLWithPath: CommandLine.arguments[2]))
let vt = try await v.loadTracks(withMediaType: .video)[0]; let d = try await v.load(.duration)
let comp = AVMutableComposition()
try comp.addMutableTrack(withMediaType: .video, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(CMTimeRange(start: .zero, duration: d), of: vt, at: .zero)
try comp.addMutableTrack(withMediaType: .audio, preferredTrackID: kCMPersistentTrackID_Invalid)!.insertTimeRange(CMTimeRange(start: .zero, duration: d), of: try await a.loadTracks(withMediaType: .audio)[0], at: .zero)
let out = URL(fileURLWithPath: CommandLine.arguments[3]); try? FileManager.default.removeItem(at: out)
let ex = AVAssetExportSession(asset: comp, presetName: AVAssetExportPresetPassthrough)!
try await ex.export(to: out, as: .mp4)
