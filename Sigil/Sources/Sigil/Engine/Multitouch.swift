import Foundation

/// Raw trackpad reader built on the private MultitouchSupport framework (loaded at runtime).
/// Never crashes: if anything is missing (e.g. CI VM without a trackpad) `available` is false.
final class Multitouch {
    static let shared = Multitouch()

    /// Delivered on the main queue with the fingers currently touching (states 3 and 4).
    var onFrame: (([Finger]) -> Void)?
    private(set) var available = false

    private var device: UnsafeMutableRawPointer?
    private var started = false

    private typealias CreateDefaultFn = @convention(c) () -> UnsafeMutableRawPointer?
    private typealias RegisterFn = @convention(c) (UnsafeMutableRawPointer, MTContactCallback) -> Void
    private typealias StartFn = @convention(c) (UnsafeMutableRawPointer, Int32) -> Void

    private init() {}

    /// Idempotent. Sets `available`.
    func start() {
        if started { return }
        started = true
        guard let lib = dlopen("/System/Library/PrivateFrameworks/MultitouchSupport.framework/MultitouchSupport", RTLD_NOW),
              let pCreate = dlsym(lib, "MTDeviceCreateDefault"),
              let pRegister = dlsym(lib, "MTRegisterContactFrameCallback"),
              let pStart = dlsym(lib, "MTDeviceStart")
        else { available = false; return }
        let create = unsafeBitCast(pCreate, to: CreateDefaultFn.self)
        let register = unsafeBitCast(pRegister, to: RegisterFn.self)
        let startDevice = unsafeBitCast(pStart, to: StartFn.self)
        guard let dev = create() else { available = false; return }
        device = dev
        register(dev, mtContactCallback)
        startDevice(dev, 0)
        available = true
    }

    fileprivate func deliver(_ fingers: [Finger]) {
        onFrame?(fingers)
    }
}

typealias MTContactCallback = @convention(c) (Int32, UnsafeMutableRawPointer?, Int32, Double, Int32) -> Int32

// Only touched from the multitouch callback thread.
private var lastFrameWasEmpty = false

/// Non-capturing C callback (runs on a private multitouch thread).
private let mtContactCallback: MTContactCallback = { _, data, count, _, _ in
    var fingers: [Finger] = []
    if let base = data, count > 0, count < 32 {
        let stride = 96
        for i in 0..<Int(count) {
            let p = base + i * stride
            let state = p.load(fromByteOffset: 20, as: Int32.self)
            guard state == 3 || state == 4 else { continue }
            let id = p.load(fromByteOffset: 16, as: Int32.self)
            let x = Double(p.load(fromByteOffset: 32, as: Float.self))
            let y = Double(p.load(fromByteOffset: 36, as: Float.self))
            let size = Double(p.load(fromByteOffset: 48, as: Float.self))
            fingers.append(Finger(id: id, x: x, y: y, size: size, state: state))
        }
    }
    if fingers.isEmpty {
        if lastFrameWasEmpty { return 0 }   // don't spam the main queue with empty frames
        lastFrameWasEmpty = true
    } else {
        lastFrameWasEmpty = false
    }
    DispatchQueue.main.async {
        Multitouch.shared.deliver(fingers)
    }
    return 0
}
