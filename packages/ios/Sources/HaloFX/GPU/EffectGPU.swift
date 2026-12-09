import Foundation
#if canImport(Metal)
import Metal
#endif

/// The one shared Metal context of the effects system ([GPU Shared Metal Resource Architecture](docs/effects/gpu/HALO_GPU_SHARED_METAL_RESOURCE_ARCHITECTURE.md)).
/// Engines never create their own device or queue: they borrow buffers and textures from these pools for a frame or a show
/// and give them back. `shared` is nil where there is no Metal device; callers then keep the Canvas renderer.
///
/// `@unchecked Sendable` justification: every stored property is immutable after init, Metal devices, queues and resources
/// are thread-safe to create and use from any thread, and the pools guard their own state with a `Mutex`.
final class EffectGPU: @unchecked Sendable {
    #if canImport(Metal)
    let device: any MTLDevice
    let queue: any MTLCommandQueue
    let buffers: EffectResourcePool<Int, any MTLBuffer>
    let textures: EffectResourcePool<TextureKey, any MTLTexture>
    #endif
    /// Highest Apple GPU family supported (6…9), 0 when unknown. Capability, never a device name.
    let gpuFamily: Int

    /// What a pooled texture is: two textures with the same key are interchangeable.
    struct TextureKey: Hashable, Sendable {
        var width: Int
        var height: Int
        var pixelFormat: UInt
        var usage: UInt
    }

    static let shared: EffectGPU? = EffectGPU()

    /// Buffers come in power-of-two buckets from 4 KB, so a show's slightly different sizes still reuse one allocation.
    static func bucket(forLength length: Int) -> Int {
        let minimum = 4096
        guard length > minimum else { return minimum }
        return 1 << (Int.bitWidth - (length - 1).leadingZeroBitCount)
    }

    #if canImport(Metal)
    private init?() {
        guard let device = MTLCreateSystemDefaultDevice(), let queue = device.makeCommandQueue() else { return nil }
        queue.label = "halo.effects"
        self.device = device
        self.queue = queue
        let families: [(MTLGPUFamily, Int)] = [(.apple9, 9), (.apple8, 8), (.apple7, 7), (.apple6, 6)]
        gpuFamily = families.first { device.supportsFamily($0.0) }?.1 ?? 0
        buffers = EffectResourcePool { [device] length in
            device.makeBuffer(length: length, options: .storageModeShared)
        } bytes: { $0.length }
        textures = EffectResourcePool { [device] key in
            let descriptor = MTLTextureDescriptor.texture2DDescriptor(
                pixelFormat: MTLPixelFormat(rawValue: key.pixelFormat) ?? .bgra8Unorm,
                width: key.width, height: key.height, mipmapped: false)
            descriptor.usage = MTLTextureUsage(rawValue: key.usage)
            descriptor.storageMode = .private
            return device.makeTexture(descriptor: descriptor)
        } bytes: { $0.allocatedSize }
    }

    /// A shared-storage buffer of at least `length` bytes (its bucket's size). Give it back with `recycle(_:)`.
    func buffer(length: Int) -> (any MTLBuffer)? { buffers.acquire(Self.bucket(forLength: length)) }

    func recycle(_ buffer: any MTLBuffer) { buffers.release(buffer, as: buffer.length) }

    /// A private 2D texture. Give it back with `recycle(_:)`.
    func texture(width: Int, height: Int, format: MTLPixelFormat, usage: MTLTextureUsage) -> (any MTLTexture)? {
        textures.acquire(TextureKey(width: width, height: height, pixelFormat: format.rawValue, usage: usage.rawValue))
    }

    func recycle(_ texture: any MTLTexture) {
        textures.release(texture, as: TextureKey(width: texture.width, height: texture.height,
                                                 pixelFormat: texture.pixelFormat.rawValue, usage: texture.usage.rawValue))
    }

    /// Frees everything idle (memory warning, or the effects screen left). Borrowed resources are untouched.
    func purge() {
        buffers.purge()
        textures.purge()
    }
    #else
    private init?() { nil }
    #endif
}

/// A keyed pool of reusable GPU resources. `acquire` hands out an idle one or makes a new one; `release` takes it back.
/// `outstanding` must be 0 after a show: anything else is a leak.
///
/// `@unchecked Sendable` justification: all mutable state is behind `lock`, and Metal resources (the pooled type in
/// production) are safe to hand between threads. A `Mutex` doesn't fit: its region checking refuses a non-Sendable
/// `Resource` (`any MTLBuffer`), which is exactly what the pool stores.
final class EffectResourcePool<Key: Hashable & Sendable, Resource>: @unchecked Sendable {
    private let lock = NSLock()
    private var idle: [Key: [Resource]] = [:]
    private var outstandingCount = 0
    private var idleByteCount = 0
    private var madeCount = 0
    private let make: (Key) -> Resource?
    private let bytes: (Resource) -> Int

    init(make: @escaping (Key) -> Resource?, bytes: @escaping (Resource) -> Int) {
        self.make = make
        self.bytes = bytes
    }

    func acquire(_ key: Key) -> Resource? {
        lock.withLock {
            if let resource = idle[key]?.popLast() {
                idleByteCount -= bytes(resource)
                outstandingCount += 1
                return resource
            }
            guard let resource = make(key) else { return nil }
            madeCount += 1
            outstandingCount += 1
            return resource
        }
    }

    func release(_ resource: Resource, as key: Key) {
        lock.withLock {
            idle[key, default: []].append(resource)
            idleByteCount += bytes(resource)
            outstandingCount = max(0, outstandingCount - 1)
        }
    }

    func purge() {
        lock.withLock {
            idle = [:]
            idleByteCount = 0
        }
    }

    /// Resources handed out and not yet given back.
    var outstanding: Int { lock.withLock { outstandingCount } }
    /// Bytes held idle, ready for reuse.
    var idleBytes: Int { lock.withLock { idleByteCount } }
    /// Resources ever made (reuse keeps this flat).
    var made: Int { lock.withLock { madeCount } }
}
