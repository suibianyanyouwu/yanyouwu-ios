//
//  LocalLLM.swift
//  llama.cpp 引擎的 Swift 封装：加载模型、同步流式生成、UTF-8 跨 token 字节拼装、中断。
//  对应 Android 版 Engine.java 里的 DeltaDecoder + Native.nativeGenerate。
//

import Foundation

/// C 回调：逐 token 字节片段汇聚到 TokenSink，再按完整 UTF-8 字符解码成 String 回调给上层
private final class TokenSink {
    var pending = Data()
    let onDelta: (String) -> Void

    init(onDelta: @escaping (String) -> Void) {
        self.onDelta = onDelta
    }

    func append(_ bytes: UnsafeRawPointer?, _ len: Int) {
        guard let bytes, len > 0 else { return }
        pending.append(bytes.assumingMemoryBound(to: UInt8.self), count: len)
        // 一个汉字的 UTF-8 可能被切在两个 token 之间：解不出来就继续攒着，等下一个片段
        if let s = String(data: pending, encoding: .utf8) {
            pending.removeAll(keepingCapacity: true)
            if !s.isEmpty { onDelta(s) }
        }
    }

    func flush() {
        guard !pending.isEmpty else { return }
        if let s = String(data: pending, encoding: .utf8), !s.isEmpty {
            onDelta(s)
        }
        pending.removeAll()
    }
}

private func yywTokenTrampoline(_ bytes: UnsafeRawPointer?, _ len: Int, _ ctx: UnsafeMutableRawPointer?) {
    guard let ctx else { return }
    let sink = Unmanaged<TokenSink>.fromOpaque(ctx).takeUnretainedValue()
    sink.append(bytes, len)
}

final class LocalLLM: @unchecked Sendable {
    private var engine: OpaquePointer?
    private let lock = NSLock()
    let modelPath: String

    /// 与 Android 端相同的上下文参数：n_ctx = 4096，n_batch = 512
    init(modelPath: String, nCtx: Int = 4096, threads: Int, nBatch: Int = 512) throws {
        self.modelPath = modelPath
        guard let e = modelPath.withCString({ yyw_engine_create($0, Int32(nCtx), Int32(threads), Int32(nBatch)) }) else {
            let msg = String(cString: yyw_engine_last_error())
            throw EngineError.modelLoadFailed(msg.isEmpty ? "未知错误" : msg)
        }
        self.engine = e
    }

    deinit {
        close()
    }

    /// 是否真正编入了 llama.cpp（0 = 占位实现，只能浏览图书馆）
    static var hasLlama: Bool { yyw_engine_has_llama() != 0 }

    func abort() {
        lock.lock()
        let e = engine
        lock.unlock()
        if let e { yyw_engine_abort(e) }
    }

    func close() {
        lock.lock()
        let e = engine
        engine = nil
        lock.unlock()
        if let e { yyw_engine_free(e) }
    }

    /// 同步生成。返回值与原生一致：>=0 生成的 token 数；-1 解码失败；-2 prompt 超上下文；-3 内存不足；-10 未集成 llama.cpp
    @discardableResult
    func generate(prompt: String, maxTokens: Int, onDelta: @escaping (String) -> Void) -> Int {
        lock.lock()
        let e = engine
        lock.unlock()
        guard let e else { return -1 }

        let promptData = Data(prompt.utf8)
        let sink = TokenSink(onDelta: onDelta)
        let sinkPtr = Unmanaged.passUnretained(sink).toOpaque()
        let rc: Int32 = promptData.withUnsafeBytes { raw -> Int32 in
            guard let base = raw.baseAddress else { return -1 }
            return yyw_engine_generate(e, base, Int32(raw.count), Int32(maxTokens), yywTokenTrampoline, sinkPtr)
        }
        sink.flush()
        return Int(rc)
    }
}
