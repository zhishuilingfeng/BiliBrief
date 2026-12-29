import AVFoundation
import Flutter
import UIKit

@main
@objc class AppDelegate: FlutterAppDelegate, FlutterImplicitEngineDelegate {
  override func application(
    _ application: UIApplication,
    didFinishLaunchingWithOptions launchOptions: [UIApplication.LaunchOptionsKey: Any]?
  ) -> Bool {
    return super.application(application, didFinishLaunchingWithOptions: launchOptions)
  }

  func didInitializeImplicitFlutterEngine(_ engineBridge: FlutterImplicitEngineBridge) {
    GeneratedPluginRegistrant.register(with: engineBridge.pluginRegistry)
    guard let registrar = engineBridge.pluginRegistry.registrar(forPlugin: "BriefAudio") else { return }
    let channel = FlutterMethodChannel(name: "io.github.zhishuilingfeng.bilibrief/device",
                                       binaryMessenger: registrar.messenger())
    channel.setMethodCallHandler { call, result in
      guard let args = call.arguments as? [String: String] else { result(0); return }
      if call.method == "localOnly", let path = args["path"] {
        var url = URL(fileURLWithPath: path)
        var values = URLResourceValues()
        values.isExcludedFromBackup = true
        do { try url.setResourceValues(values); result(true) }
        catch { result(false) }
        return
      }
      guard call.method == "decode", let input = args["input"],
            let output = args["output"], let stop = args["stop"] else {
        result(FlutterMethodNotImplemented)
        return
      }
      Task.detached(priority: .userInitiated) {
        let format = (try? await AppDelegate.decode(input, output, stop)) ?? 0
        DispatchQueue.main.async { result(format) }
      }
    }
  }

  private nonisolated static func decode(_ input: String, _ output: String, _ stop: String) async throws -> Int {
    let asset = AVURLAsset(url: URL(fileURLWithPath: input))
    guard let track = try await asset.loadTracks(withMediaType: .audio).first else { return 0 }
    let reader = try AVAssetReader(asset: asset)
    let pcm = AVAssetReaderTrackOutput(track: track, outputSettings: [
      AVFormatIDKey: kAudioFormatLinearPCM, AVSampleRateKey: 16000, AVNumberOfChannelsKey: 1,
      AVLinearPCMBitDepthKey: 16, AVLinearPCMIsFloatKey: false,
      AVLinearPCMIsBigEndianKey: false, AVLinearPCMIsNonInterleaved: false
    ])
    guard reader.canAdd(pcm) else { return 0 }
    reader.add(pcm)
    guard reader.startReading() else { return 0 }
    defer { reader.cancelReading() }
    let fs = FileManager.default
    guard fs.createFile(atPath: output, contents: nil),
          let file = FileHandle(forWritingAtPath: output) else { return 0 }
    defer { try? file.close() }
    var count = 0
    while let sample = pcm.copyNextSampleBuffer() {
      if fs.fileExists(atPath: stop) { return 0 }
      guard let buf = CMSampleBufferGetDataBuffer(sample) else { return 0 }
      let length = CMBlockBufferGetDataLength(buf)
      var data = Data(count: length)
      let status = data.withUnsafeMutableBytes { raw -> OSStatus in
        guard let base = raw.baseAddress else { return -1 }
        return CMBlockBufferCopyDataBytes(buf, atOffset: 0, dataLength: length, destination: base)
      }
      guard status == kCMBlockBufferNoErr else { return 0 }
      try file.write(contentsOf: data)
      count += length
      if count > 6 * 3600 * 32000 { return 0 }
    }
    return reader.status == .completed && count > 0 ? 16000 * 16 + 1 : 0
  }
}
