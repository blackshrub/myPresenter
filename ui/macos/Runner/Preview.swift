import Accelerate
import Cocoa
import FlutterMacOS

/// Reads only the most recently published slot. No backpressure from a slow
/// operator window reaches the renderer. A pool cap also bounds GPU retention.
private final class Preview: NSObject, FlutterTexture {
  let base: UnsafeMutableRawPointer
  let length, width, height, stride: Int
  private let pool: CVPixelBufferPool
  private let limit = [kCVPixelBufferPoolAllocationThresholdKey: 4] as CFDictionary
  private let lock = NSLock()
  private var copied: UInt64 = 0
  private var latest: CVPixelBuffer?
  private var announced: UInt64 = 0
  private var count: Int64 = 0
  private var fingerprint: Int64 = 0

  init?(_ name: String) {
    guard name.utf8.count == 29, name.hasPrefix("/mpp-"),
          name.dropFirst(5).utf8.allSatisfy({ (48...57).contains($0) || (97...102).contains($0) }) else { return nil }
    let fd = mp_open(name)
    guard fd >= 0 else { return nil }
    defer { Darwin.close(fd) }
    var info = stat()
    guard fstat(fd, &info) == 0, info.st_size >= 64, info.st_size <= 512 * 1024 * 1024 else { return nil }
    let size = Int(info.st_size)
    guard let address = mmap(nil, size, PROT_READ, MAP_SHARED, fd, 0), address != MAP_FAILED else { return nil }
    var keep = false
    defer { if !keep { munmap(address, size) } }
    let h = address.assumingMemoryBound(to: UInt32.self)
    let w = Int(h[2]), y = Int(h[3]), row = Int(h[4])
    guard h[0] == 0x5650504d, h[1] == 1, h[5] == 1, h[6] == 3, h[7] == 64,
          w > 0, w <= 8192, y > 0, y <= 8192, row >= w * 4, row <= 32768,
          64 + 3 * row * y <= size else { return nil }
    var buffers: CVPixelBufferPool?
    let format: [CFString: Any] = [
      kCVPixelBufferWidthKey: w, kCVPixelBufferHeightKey: y,
      kCVPixelBufferPixelFormatTypeKey: kCVPixelFormatType_32BGRA,
      kCVPixelBufferMetalCompatibilityKey: true, kCVPixelBufferIOSurfacePropertiesKey: [:],
    ]
    guard CVPixelBufferPoolCreate(nil, nil, format as CFDictionary, &buffers) == kCVReturnSuccess,
          let buffers else { return nil }
    base = address
    length = size
    width = w
    height = y
    stride = row
    pool = buffers
    keep = true
  }

  deinit { munmap(base, length) }

  var sequence: UInt64 { mp_sequence(base) }

  // Main thread only. An off-screen Flutter texture may not be sampled.
  func notifyIfNeeded(_ notify: () -> Void) {
    let seq = sequence
    if announced != seq {
      announced = seq
      notify()
    }
  }

  var frames: [Int64] {
    lock.lock()
    defer { lock.unlock() }
    return [count, fingerprint]
  }

  // Called on Flutter's raster thread.
  func copyPixelBuffer() -> Unmanaged<CVPixelBuffer>? {
    guard let (_, buffer) = frame() else { return nil }
    return Unmanaged.passRetained(buffer)
  }

  // A detached operator monitor and Flutter can sample the same frame.
  // Convert once. Neither reader ever locks the core's producer.
  func frame() -> (UInt64, CVPixelBuffer)? {
    lock.lock()
    defer { lock.unlock() }
    let sequence = self.sequence
    guard sequence > 0 else { return nil }
    if sequence == copied, let latest { return (copied, latest) }
    var buffer: CVPixelBuffer?
    guard CVPixelBufferPoolCreatePixelBufferWithAuxAttributes(nil, pool, limit, &buffer) == kCVReturnSuccess,
          let buffer, CVPixelBufferLockBaseAddress(buffer, []) == kCVReturnSuccess else { return nil }
    defer { CVPixelBufferUnlockBaseAddress(buffer, []) }
    let slot = Int((sequence - 1) % 3)
    var input = vImage_Buffer(data: base + 64 + slot * stride * height,
                              height: UInt(height), width: UInt(width), rowBytes: stride)
    guard let pixels = CVPixelBufferGetBaseAddress(buffer) else { return nil }
    let row = CVPixelBufferGetBytesPerRow(buffer)
    var output = vImage_Buffer(data: pixels, height: UInt(height), width: UInt(width), rowBytes: row)
    guard vImagePermuteChannels_ARGB8888(&input, &output, [2, 1, 0, 3], 0) == kvImageNoError,
          mp_still_valid(base, sequence) else { return nil }
    // Only the integration test needs pixel signatures. Never scan them in a show.
    #if DEBUG
    var hash: Int64 = 0
    for y in Swift.stride(from: 0, to: height, by: 4) {
      let p = (pixels + y * row).assumingMemoryBound(to: UInt32.self)
      for x in Swift.stride(from: 0, to: width, by: 4) {
        hash = (hash &* 31) ^ Int64(p[x])
      }
    }
    fingerprint = hash
    #endif
    copied = sequence
    count += 1
    latest = buffer
    return (sequence, buffer)
  }
}

/// A detachable monitor is just a window onto the existing IOSurface, with
/// system window controls. Live status and the selected feed come from Flutter.
private final class Monitor: NSWindow {
  private let picture = CALayer()
  private var source: Preview?
  private var last: UInt64 = 0
  private var held: CVPixelBuffer?
  private var pending = false
  private(set) var lastFrame: Int64 = 0

  init(title: String, full: String, pin: String) {
    super.init(contentRect: NSRect(x: 0, y: 0, width: 640, height: 360),
               styleMask: [.titled, .closable, .resizable, .miniaturizable],
               backing: .buffered, defer: false)
    self.title = title
    isReleasedWhenClosed = false
    minSize = NSSize(width: 300, height: 200)
    appearance = NSAppearance(named: .darkAqua)
    backgroundColor = .black
    collectionBehavior = [.fullScreenPrimary]
    picture.contentsGravity = .resizeAspect
    contentView?.layer = picture
    contentView?.wantsLayer = true
    let button = NSButton(image: NSImage(systemSymbolName: "pin", accessibilityDescription: pin)!,
                          target: self, action: #selector(pinWindow(_:)))
    button.setButtonType(.pushOnPushOff)
    button.imagePosition = .imageOnly
    button.bezelStyle = .accessoryBarAction
    button.toolTip = pin
    button.setAccessibilityLabel(pin)
    button.sizeToFit()
    let accessory = NSTitlebarAccessoryViewController()
    accessory.layoutAttribute = .right
    accessory.view = button
    addTitlebarAccessoryViewController(accessory)
    standardWindowButton(.zoomButton)?.toolTip = full
    center()
  }

  @objc private func pinWindow(_ sender: NSButton) {
    level = sender.state == .on ? .floating : .normal
  }

  func update(_ next: Preview?, title: String, hidden: Bool) {
    if self.title != title { self.title = title }
    if source !== next || hidden {
      source = hidden ? nil : next
      last = 0
      if hidden || next != nil {
        lastFrame = 0
        display(nil)
      }
    }
  }

  private func display(_ buffer: CVPixelBuffer?) {
    held = buffer
    CATransaction.begin()
    CATransaction.setDisableActions(true)
    picture.contents = buffer.flatMap { CVPixelBufferGetIOSurface($0)?.takeUnretainedValue() }
    CATransaction.commit()
  }

  func refresh() {
    guard !pending, occlusionState.contains(.visible), let source, source.sequence != last else { return }
    pending = true
    DispatchQueue.global(qos: .userInitiated).async { [weak self] in
      let frame = source.frame()
      DispatchQueue.main.async {
        guard let self else { return }
        self.pending = false
        guard self.source === source, let (seq, buffer) = frame else { return }
        self.display(buffer)
        self.last = seq
        self.lastFrame = Int64(Date().timeIntervalSince1970 * 1000)
      }
    }
  }
}

final class PreviewTextures {
  private let registry: FlutterTextureRegistry
  private let channel: FlutterMethodChannel
  private var textures: [Int64: Preview] = [:]
  private var timer: Timer?
  private var monitor: Monitor?
  var visible = true {
    didSet { schedule() }
  }

  init(_ registrar: FlutterPluginRegistrar) {
    registry = registrar.textures
    channel = FlutterMethodChannel(name: "mypresenter/preview", binaryMessenger: registrar.messenger)
    channel.setMethodCallHandler { [weak self] call, result in
      guard let self else { return result(nil) }
      self.handle(call, result)
    }
  }

  private func handle(_ call: FlutterMethodCall, _ result: FlutterResult) {
    let id = (call.arguments as? NSNumber)?.int64Value ?? -1
    switch call.method {
    case "open":
      guard let name = call.arguments as? String, let preview = Preview(name) else {
        return result(FlutterError(code: "preview", message: "Preview unavailable", details: nil))
      }
      let key = registry.register(preview)
      guard key != 0 else {
        return result(FlutterError(code: "texture", message: "Texture unavailable", details: nil))
      }
      textures[key] = preview
      schedule()
      result(key)
    case "close":
      if textures.removeValue(forKey: id) != nil { registry.unregisterTexture(id) }
      schedule()
      result(nil)
    case "popout":
      guard let args = call.arguments as? [Any], args.count >= 4, let op = args[0] as? String,
            let title = args[2] as? String, let hidden = args[3] as? Bool else { return result(nil) }
      switch op {
      case "open":
        guard args.count == 6, let full = args[4] as? String, let pin = args[5] as? String else {
          return result(false)
        }
        monitor?.close()
        monitor = Monitor(title: title, full: full, pin: pin)
        monitor?.orderFront(nil)
        schedule()
        result(true)
      case "update":
        guard let window = monitor, window.isVisible || window.isMiniaturized else {
          monitor = nil
          schedule()
          return result(-1)
        }
        let key = (args[1] as? NSNumber)?.int64Value ?? -1
        window.update(textures[key], title: title, hidden: hidden)
        result(window.lastFrame)
      default:
        monitor?.close()
        monitor = nil
        schedule()
        result(false)
      }
    case "frames": result(textures[id]?.frames)
    default: result(FlutterMethodNotImplemented)
    }
  }

  private func schedule() {
    guard visible || monitor != nil, !textures.isEmpty else {
      timer?.invalidate()
      timer = nil
      return
    }
    if timer != nil { return }
    let tick = Timer(timeInterval: 1 / 60, repeats: true) { [weak self] _ in self?.refresh() }
    tick.tolerance = 0.002
    RunLoop.main.add(tick, forMode: .common)
    timer = tick
  }

  private func refresh() {
    if visible {
      for (id, texture) in textures {
        texture.notifyIfNeeded { registry.textureFrameAvailable(id) }
      }
    }
    monitor?.refresh()
  }

  deinit { timer?.invalidate() }
}
