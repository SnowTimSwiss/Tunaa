import AVFoundation
import Flutter
import UIKit

/// Microphone, tone playback and settings for the Dart side (lib/native.dart).
final class TunaaNative {
  private let calls: FlutterMethodChannel
  private let audio: FlutterBasicMessageChannel
  private let session = AVAudioSession.sharedInstance()

  private var engine: AVAudioEngine?
  private var player: AVAudioPlayer?
  private var wantsMicrophone = false

  init(messenger: FlutterBinaryMessenger) {
    calls = FlutterMethodChannel(name: "tunaa/native", binaryMessenger: messenger)
    audio = FlutterBasicMessageChannel(
      name: "tunaa/audio", binaryMessenger: messenger, codec: FlutterBinaryCodec.sharedInstance())
    calls.setMethodCallHandler { [weak self] call, result in self?.handle(call, result) }

    let center = NotificationCenter.default
    center.addObserver(
      self, selector: #selector(interrupted(_:)), name: AVAudioSession.interruptionNotification, object: nil)
    center.addObserver(
      self, selector: #selector(configurationChanged(_:)), name: .AVAudioEngineConfigurationChange, object: nil)
  }

  private func handle(_ call: FlutterMethodCall, _ result: @escaping FlutterResult) {
    let args = call.arguments as? [String: Any] ?? [:]
    switch call.method {
    case "micStatus":
      result(status())
    case "requestMic":
      session.requestRecordPermission { _ in
        DispatchQueue.main.async { result(self.status()) }
      }
    case "start":
      do {
        result(try startMicrophone())
      } catch {
        stopMicrophone()
        result(FlutterError(code: "microphone", message: error.localizedDescription, details: nil))
      }
    case "stop":
      stopMicrophone()
      result(nil)
    case "play":
      guard let pcm = args["samples"] as? FlutterStandardTypedData, let rate = args["rate"] as? Int else {
        return result(FlutterError(code: "arguments", message: nil, details: nil))
      }
      do {
        try play(pcm.data, rate: rate)
        result(nil)
      } catch {
        result(FlutterError(code: "playback", message: error.localizedDescription, details: nil))
      }
    case "stopPlaying":
      player?.stop()
      player = nil
      result(nil)
    case "openSettings":
      if let url = URL(string: UIApplication.openSettingsURLString) { UIApplication.shared.open(url) }
      result(nil)
    case "openLink":
      guard let text = call.arguments as? String, let url = URL(string: text) else { return result(false) }
      UIApplication.shared.open(url) { result($0) }
    case "load":
      result(UserDefaults.standard.dictionary(forKey: Self.settingsKey) ?? [:])
    case "save":
      var all = UserDefaults.standard.dictionary(forKey: Self.settingsKey) ?? [:]
      if let key = args["key"] as? String { all[key] = args["value"] as? String }
      UserDefaults.standard.set(all, forKey: Self.settingsKey)
      result(nil)
    default:
      result(FlutterMethodNotImplemented)
    }
  }

  private static let settingsKey = "tunaa"

  /// iOS asks only once, so a refusal always means "go to Settings".
  private func status() -> String {
    switch session.recordPermission {
    case .granted: return "granted"
    case .denied: return "blocked"
    default: return "denied"
    }
  }

  // MARK: Microphone

  private func startMicrophone() throws -> Double {
    stopMicrophone()
    // Measurement mode switches off the voice processing that eats ringing strings.
    try session.setCategory(.record, mode: .measurement)
    try? session.setPreferredIOBufferDuration(0.02)
    try session.setActive(true)

    let engine = AVAudioEngine()
    let format = engine.inputNode.inputFormat(forBus: 0)
    guard format.sampleRate > 0, format.channelCount > 0 else {
      throw NSError(
        domain: "tunaa", code: 1, userInfo: [NSLocalizedDescriptionKey: "No microphone available"])
    }
    // A sink node delivers ~20 ms chunks; an input tap would batch 100 ms.
    let channel = audio
    let sink = AVAudioSinkNode { _, frames, buffers -> OSStatus in
      let first = buffers.pointee.mBuffers
      guard let bytes = first.mData, frames > 0 else { return noErr }
      // The input format is non-interleaved, so buffer 0 is the first channel.
      let count = min(Int(frames) * MemoryLayout<Float32>.size, Int(first.mDataByteSize))
      let data = Data(bytes: bytes, count: count)
      DispatchQueue.main.async { channel.sendMessage(data) }
      return noErr
    }
    engine.attach(sink)
    engine.connect(engine.inputNode, to: sink, format: format)
    engine.prepare()
    try engine.start()

    self.engine = engine
    wantsMicrophone = true
    UIApplication.shared.isIdleTimerDisabled = true
    return format.sampleRate
  }

  private func stopMicrophone() {
    wantsMicrophone = false
    engine?.stop()
    engine = nil
    UIApplication.shared.isIdleTimerDisabled = false
  }

  /// After a call, Siri or a plugged-in headset the engine is dead and the
  /// sample rate may differ, so Dart starts over from scratch.
  private func askForRestart() {
    guard wantsMicrophone else { return }
    calls.invokeMethod("microphoneLost", arguments: nil)
  }

  @objc private func interrupted(_ note: Notification) {
    guard let raw = note.userInfo?[AVAudioSessionInterruptionTypeKey] as? UInt,
      AVAudioSession.InterruptionType(rawValue: raw) == .ended
    else { return }
    DispatchQueue.main.async { self.askForRestart() }
  }

  @objc private func configurationChanged(_ note: Notification) {
    DispatchQueue.main.async {
      // The engine stops itself when the change matters. If it still runs, leave
      // it alone: restarting could trigger the next change, and so on.
      guard let changed = note.object as? AVAudioEngine, changed === self.engine, !changed.isRunning
      else { return }
      self.askForRestart()
    }
  }

  // MARK: Reference tone

  private func play(_ pcm: Data, rate: Int) throws {
    player?.stop()
    try session.setCategory(.playback, mode: .default)
    try session.setActive(true)
    let player = try AVAudioPlayer(data: Self.wav(pcm, rate: rate))
    player.play()
    self.player = player
  }

  /// Wraps mono 16-bit samples in a WAV header.
  private static func wav(_ pcm: Data, rate: Int) -> Data {
    var out = Data()
    func text(_ s: String) { out.append(contentsOf: s.utf8) }
    func u32(_ v: Int) { withUnsafeBytes(of: UInt32(v).littleEndian) { out.append(contentsOf: $0) } }
    func u16(_ v: Int) { withUnsafeBytes(of: UInt16(v).littleEndian) { out.append(contentsOf: $0) } }
    text("RIFF"); u32(36 + pcm.count); text("WAVE")
    text("fmt "); u32(16); u16(1); u16(1); u32(rate); u32(rate * 2); u16(2); u16(16)
    text("data"); u32(pcm.count)
    out.append(pcm)
    return out
  }
}
