import Compression
import CryptoKit
import Foundation
import JavaScriptCore
import os.log

/// A source a script registered through `lx.send('inited', …)`.
struct LXRegisteredSource: Equatable {
    let id: String
    let name: String
    let qualitys: [String]
}

/// One LX custom-source script running in its own JavaScriptCore context,
/// following the protocol KMusic implements (see kmusic-re findings §4):
/// the native side injects the `lx` global (`request` / `on` / `send` /
/// `utils.zlib` / `utils.crypto.md5` / `currentScriptInfo`), evaluates a
/// small compatibility layer, then the user script, then an adapter that
/// maps `module.exports`-style sources onto the same event protocol.
final class LXJSEngine {
    static let userAgent = "Mozilla/5.0 (iPhone; CPU iPhone OS 17_0 like Mac OS X) "
        + "AppleWebKit/605.1.15 (KHTML, like Gecko) lx-music-mobile/2.12.0 Mobile Safari/605.1.15"

    let scriptID: UUID
    private(set) var registeredSources: [String: LXRegisteredSource] = [:]

    private let log = Logger(subsystem: "sb.moe.imusic", category: "lx-engine")
    private let queue = DispatchQueue(label: "sb.moe.imusic.lx-engine")
    private let errorLock = NSLock()
    private var storedError: String?
    /// The most recent failure this engine hit (script exception,
    /// rejected handler, missing handler) — kept so a silent nil at
    /// resolve time can be explained to the user afterwards. Most
    /// recent wins: the settings page and the failure toast should
    /// describe the attempt the user just made, not a stale error an
    /// earlier track left behind.
    var lastError: String? {
        errorLock.lock()
        defer { errorLock.unlock() }
        return storedError
    }

    private func recordError(_ message: String) {
        errorLock.lock()
        defer { errorLock.unlock() }
        storedError = message
    }

    /// JS timers (`setTimeout` / `setInterval`) armed through the
    /// native bridge: specs by JS timer id, touched only on the engine
    /// queue like all other JS-facing state.
    private var timerSpecs: [Int: (delayMS: Double, isRepeating: Bool)] = [:]
    private var timerWorkItems: [Int: DispatchWorkItem] = [:]

    private var context: JSContext!
    private var requestHandlers: [JSValue] = []
    private var pending: [Int: CheckedContinuation<String?, Never>] = [:]
    private var pendingTimeouts: [Int: DispatchWorkItem] = [:]
    private var pendingCounter = 0
    private let session: URLSession

    init(script: LXSourceScript) {
        scriptID = script.id
        let config = URLSessionConfiguration.default
        config.timeoutIntervalForRequest = 30
        session = URLSession(configuration: config)
        queue.sync { buildContext(script: script) }
    }

    // MARK: - Resolution

    /// Asks this engine's script for a playback URL. Handlers are tried in
    /// registration order; an empty result or rejection moves to the next.
    func resolveMusicURL(source: String, musicInfo: [String: Any], quality: String) async -> String? {
        await withCheckedContinuation { continuation in
            queue.async {
                guard !self.requestHandlers.isEmpty else {
                    self.recordError("LX 脚本未注册 request 处理器（初始化失败）")
                    continuation.resume(returning: nil)
                    return
                }
                self.pendingCounter += 1
                let requestID = self.pendingCounter
                self.pending[requestID] = continuation
                let timeout = DispatchWorkItem { [weak self] in
                    // A timeout used to be the one silent failure: the
                    // resolve returned nil with nothing recorded, so
                    // the failure toast could not tell "script too
                    // slow" from "script refused the track".
                    self?.recordError("LX 脚本解析超时（60 秒未返回）")
                    self?.finish(requestID: requestID, url: nil)
                }
                self.pendingTimeouts[requestID] = timeout
                // 60 s, not 25: aggregate sources walk long backend
                // ladders with per-request 5 s timeouts of their own
                // (the user's aggregate needed ~20 s for one KuWo
                // lossless URL on a fast network, before any
                // device-side latency), and a 25 s cap killed resolves
                // that were about to succeed.
                self.queue.asyncAfter(deadline: .now() + 60, execute: timeout)
                self.tryHandler(index: 0, requestID: requestID, source: source,
                                musicInfo: musicInfo, quality: quality)
            }
        }
    }

    private func tryHandler(index: Int, requestID: Int, source: String,
                            musicInfo: [String: Any], quality: String) {
        guard pending[requestID] != nil else { return }
        guard index < requestHandlers.count else {
            finish(requestID: requestID, url: nil)
            return
        }
        let payload: [String: Any] = [
            "action": "musicUrl",
            "source": source,
            "info": ["type": quality, "musicInfo": musicInfo],
        ]
        guard let argument = JSValue(object: payload, in: context),
              let result = requestHandlers[index].call(withArguments: [argument]),
              !result.isUndefined
        else {
            tryHandler(index: index + 1, requestID: requestID, source: source,
                       musicInfo: musicInfo, quality: quality)
            return
        }
        if result.isString {
            let url = result.toString() ?? ""
            if url.isEmpty {
                tryHandler(index: index + 1, requestID: requestID, source: source,
                           musicInfo: musicInfo, quality: quality)
            } else {
                finish(requestID: requestID, url: url)
            }
            return
        }
        // Promise result: settle through then/catch.
        let onFulfilled: @convention(block) (JSValue?) -> Void = { [weak self] value in
            guard let self else { return }
            self.queue.async {
                let url = value?.isString == true ? (value?.toString() ?? "") : ""
                if url.isEmpty {
                    self.tryHandler(index: index + 1, requestID: requestID, source: source,
                                    musicInfo: musicInfo, quality: quality)
                } else {
                    self.finish(requestID: requestID, url: url)
                }
            }
        }
        let onRejected: @convention(block) (JSValue?) -> Void = { [weak self] value in
            guard let self else { return }
            self.queue.async {
                let message = value?.toString() ?? "unknown"
                self.recordError("LX 脚本解析失败：\(String(message.prefix(160)))")
                self.tryHandler(index: index + 1, requestID: requestID, source: source,
                                musicInfo: musicInfo, quality: quality)
            }
        }
        let fulfilledJS = JSValue(object: unsafeBitCast(onFulfilled, to: AnyObject.self), in: context)!
        let rejectedJS = JSValue(object: unsafeBitCast(onRejected, to: AnyObject.self), in: context)!
        result.invokeMethod("then", withArguments: [fulfilledJS, rejectedJS])
    }

    private func finish(requestID: Int, url: String?) {
        guard let continuation = pending.removeValue(forKey: requestID) else { return }
        pendingTimeouts.removeValue(forKey: requestID)?.cancel()
        continuation.resume(returning: url)
    }

    // MARK: - Context construction

    private func buildContext(script: LXSourceScript) {
        let context = JSContext()!
        self.context = context
        context.exceptionHandler = { [weak self, log] _, exception in
            let message = exception?.toString() ?? "unknown"
            log.error("LX script exception: \(message, privacy: .public)")
            self?.recordError("LX 脚本异常：\(String(message.prefix(160)))")
        }

        let lx = JSValue(newObjectIn: context)!
        lx.setObject("2.12.0", forKeyedSubscript: "version" as NSString)
        // Real-world sources destructure `lx.EVENT_NAMES` at the top of the
        // script (`const { EVENT_NAMES, request, on, send } = lx`) and die
        // on the spot when it is missing — the whole script then registers
        // nothing and every resolve silently returns nil.
        lx.setObject([
            "request": "request",
            "inited": "inited",
            "updateAlert": "updateAlert",
            "showConfigView": "showConfigView",
        ], forKeyedSubscript: "EVENT_NAMES" as NSString)
        // `rawScript` belongs to the lx-music contract: sources read
        // their own header annotations (cookies, config) out of it.
        // Without it those sources silently run unconfigured.
        var info: [String: Any] = ["name": script.name, "rawScript": script.code]
        if let version = script.version { info["version"] = version }
        if let description = script.scriptDescription { info["description"] = description }
        lx.setObject(info, forKeyedSubscript: "currentScriptInfo" as NSString)
        lx.setObject(unsafeBitCast(makeRequestBlock(), to: AnyObject.self),
                     forKeyedSubscript: "request" as NSString)
        lx.setObject(unsafeBitCast(makeOnBlock(), to: AnyObject.self),
                     forKeyedSubscript: "on" as NSString)
        lx.setObject(unsafeBitCast(makeSendBlock(), to: AnyObject.self),
                     forKeyedSubscript: "send" as NSString)

        let utils = JSValue(newObjectIn: context)!
        let zlib = JSValue(newObjectIn: context)!
        zlib.setObject(unsafeBitCast(makeZlibBlock(inflate: true), to: AnyObject.self),
                       forKeyedSubscript: "_inflateB64" as NSString)
        zlib.setObject(unsafeBitCast(makeZlibBlock(inflate: false), to: AnyObject.self),
                       forKeyedSubscript: "_deflateB64" as NSString)
        utils.setObject(zlib, forKeyedSubscript: "zlib" as NSString)
        let crypto = JSValue(newObjectIn: context)!
        let md5Block: @convention(block) (String) -> String = { value in
            Insecure.MD5.hash(data: Data(value.utf8)).map { String(format: "%02x", $0) }.joined()
        }
        crypto.setObject(unsafeBitCast(md5Block, to: AnyObject.self),
                         forKeyedSubscript: "md5" as NSString)
        utils.setObject(crypto, forKeyedSubscript: "crypto" as NSString)
        lx.setObject(utils, forKeyedSubscript: "utils" as NSString)

        context.setObject(lx, forKeyedSubscript: "lx" as NSString)

        // JavaScriptCore has no `console`; sources call console.log/error
        // freely (including inside their own catch blocks, where a missing
        // console would throw a second, masking error).
        let consoleLog: @convention(block) (String) -> Void = { [log] message in
            log.info("LX script console: \(message, privacy: .public)")
        }
        context.setObject(unsafeBitCast(consoleLog, to: AnyObject.self),
                          forKeyedSubscript: "__lxConsoleLog" as NSString)
        context.setObject(unsafeBitCast(makeSetTimerBlock(), to: AnyObject.self),
                          forKeyedSubscript: "__lxNativeSetTimer" as NSString)
        context.setObject(unsafeBitCast(makeClearTimerBlock(), to: AnyObject.self),
                          forKeyedSubscript: "__lxNativeClearTimer" as NSString)

        context.evaluateScript(Self.bootstrapJS)
        context.evaluateScript(script.code)
        context.evaluateScript(Self.moduleExportsAdapterJS)
        log.info("LX script loaded: \(script.name, privacy: .public), sources: \(self.registeredSources.keys.sorted(), privacy: .public)")
    }

    // MARK: - Native lx blocks

    private func makeOnBlock() -> @convention(block) (String, JSValue) -> Void {
        { [weak self] event, handler in
            guard let self, event == "request" else { return }
            self.requestHandlers.append(handler)
        }
    }

    private func makeSendBlock() -> @convention(block) (String, JSValue) -> Void {
        { [weak self] event, data in
            guard let self, event == "inited",
                  let object = data.toObject() as? [String: Any],
                  let sources = object["sources"] as? [String: Any]
            else { return }
            for (id, value) in sources {
                guard let source = value as? [String: Any] else { continue }
                self.registeredSources[id] = LXRegisteredSource(
                    id: id,
                    name: source["name"] as? String ?? id,
                    qualitys: (source["qualitys"] as? [Any])?.compactMap { $0 as? String } ?? []
                )
            }
        }
    }

    // MARK: - JS timers

    /// JavaScriptCore has no `setTimeout` / `setInterval` — those are
    /// host APIs, not language features — but real-world sources build
    /// their request helpers on them (HelloWorld arms a timeout before
    /// every request and its promise rejects on the missing global, so
    /// every API it tries fails instantly). The bootstrap's JS side
    /// keeps the callbacks; these blocks arm dispatch timers that call
    /// back into `__lxTimerFired` on the engine queue.
    private func makeSetTimerBlock() -> @convention(block) (Int, Double, Bool) -> Void {
        { [weak self] timerID, delayMS, isRepeating in
            guard let self else { return }
            self.queue.async {
                self.timerSpecs[timerID] = (delayMS: delayMS, isRepeating: isRepeating)
                self.scheduleTimer(timerID)
            }
        }
    }

    private func makeClearTimerBlock() -> @convention(block) (Int) -> Void {
        { [weak self] timerID in
            guard let self else { return }
            self.queue.async {
                self.timerSpecs.removeValue(forKey: timerID)
                self.timerWorkItems.removeValue(forKey: timerID)?.cancel()
            }
        }
    }

    /// Arms (or re-arms) the dispatch work item for one JS timer. Runs
    /// on the engine queue. A repeating timer re-arms after firing only
    /// if its callback did not clear it while it ran; a dead engine's
    /// timers fire once as no-ops and stop.
    private func scheduleTimer(_ timerID: Int) {
        guard let spec = timerSpecs[timerID] else { return }
        timerWorkItems[timerID]?.cancel()
        let item = DispatchWorkItem { [weak self] in
            guard let self else { return }
            guard self.timerSpecs[timerID] != nil else { return }
            if !spec.isRepeating {
                self.timerSpecs.removeValue(forKey: timerID)
                self.timerWorkItems.removeValue(forKey: timerID)
            }
            let fired = self.context.objectForKeyedSubscript("__lxTimerFired")
            _ = fired?.call(withArguments: [timerID])
            if spec.isRepeating, self.timerSpecs[timerID] != nil {
                self.scheduleTimer(timerID)
            }
        }
        timerWorkItems[timerID] = item
        queue.asyncAfter(deadline: .now() + spec.delayMS / 1000, execute: item)
    }

    private func makeRequestBlock() -> @convention(block) (JSValue, JSValue, JSValue) -> Void {
        { [weak self] urlValue, optionsValue, callback in
            guard let self else { return }
            guard let urlString = urlValue.toString(), let url = URL(string: urlString) else {
                self.invokeCallback(callback, error: "lx.request invalid URL", response: nil)
                return
            }
            let options: [String: Any] = optionsValue.isUndefined || optionsValue.isNull
                ? [:] : (optionsValue.toObject() as? [String: Any] ?? [:])
            var request = URLRequest(url: url)
            request.httpMethod = (options["method"] as? String) ?? "GET"
            request.setValue(Self.userAgent, forHTTPHeaderField: "User-Agent")
            if let headers = options["headers"] as? [String: Any] {
                for (key, value) in headers {
                    request.setValue("\(value)", forHTTPHeaderField: key)
                }
            }
            if let form = options["form"] as? [String: Any] {
                let body = form.map { key, value in
                    let k = key.addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? key
                    let v = "\(value)".addingPercentEncoding(withAllowedCharacters: .urlQueryAllowed) ?? ""
                    return "\(k)=\(v)"
                }.joined(separator: "&")
                request.httpBody = Data(body.utf8)
                if request.value(forHTTPHeaderField: "Content-Type") == nil {
                    request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
                }
            } else if let body = options["body"] {
                if let text = body as? String {
                    request.httpBody = Data(text.utf8)
                } else if JSONSerialization.isValidJSONObject(body),
                          let data = try? JSONSerialization.data(withJSONObject: body) {
                    request.httpBody = data
                    if request.value(forHTTPHeaderField: "Content-Type") == nil {
                        request.setValue("application/json", forHTTPHeaderField: "Content-Type")
                    }
                }
            }
            if let timeoutMS = options["timeout"] as? Double, timeoutMS > 0 {
                request.timeoutInterval = timeoutMS / 1000
            }
            session.dataTask(with: request) { [weak self] data, response, error in
                guard let self else { return }
                self.queue.async {
                    if let error {
                        self.invokeCallback(callback, error: error.localizedDescription, response: nil)
                        return
                    }
                    let http = response as? HTTPURLResponse
                    var headers: [String: String] = [:]
                    for (key, value) in http?.allHeaderFields ?? [:] {
                        headers["\(key)"] = "\(value)"
                    }
                    let body = data.map { String(decoding: $0, as: UTF8.self) } ?? ""
                    self.invokeCallback(callback, error: nil, response: [
                        "statusCode": http?.statusCode ?? 0,
                        "headers": headers,
                        "body": body,
                    ])
                }
            }.resume()
        }
    }

    private func invokeCallback(_ callback: JSValue, error: String?, response: [String: Any]?) {
        let errorValue: JSValue = error.map { JSValue(object: $0, in: context)! }
            ?? JSValue(nullIn: context)
        let responseValue: JSValue = response.map { JSValue(object: $0, in: context)! }
            ?? JSValue(nullIn: context)
        callback.call(withArguments: [errorValue, responseValue])
    }

    private func makeZlibBlock(inflate: Bool) -> @convention(block) (String) -> String? {
        { base64 in
            guard let data = Data(base64Encoded: base64) else { return nil }
            let result = inflate ? Self.zlibInflate(data) : Self.zlibDeflate(data)
            return result?.base64EncodedString()
        }
    }

    // MARK: - zlib (RFC 1950) via NSData's Compression support

    private static func zlibInflate(_ data: Data) -> Data? {
        if let output = try? (data as NSData).decompressed(using: .zlib) {
            return output as Data
        }
        return rawInflate(data)
    }

    /// Some sources hand `lx.utils.zlib.inflate` raw DEFLATE (RFC 1951)
    /// data with no zlib header, which NSData's `.zlib` refuses; the
    /// Compression framework's ZLIB codec is that raw form.
    private static func rawInflate(_ data: Data) -> Data? {
        for multiplier in [10, 40, 160] {
            let capacity = data.count * multiplier + 65_536
            guard capacity <= 64 * 1024 * 1024 else { return nil }
            var output = Data(count: capacity)
            let decoded = output.withUnsafeMutableBytes { outPtr -> Int in
                data.withUnsafeBytes { inPtr -> Int in
                    guard let outBase = outPtr.baseAddress, let inBase = inPtr.baseAddress else { return 0 }
                    return compression_decode_buffer(
                        outBase.assumingMemoryBound(to: UInt8.self), capacity,
                        inBase.assumingMemoryBound(to: UInt8.self), data.count,
                        nil, COMPRESSION_ZLIB)
                }
            }
            if decoded > 0, decoded < capacity {
                output.count = decoded
                return output
            }
        }
        return nil
    }

    private static func zlibDeflate(_ data: Data) -> Data? {
        guard let output = try? (data as NSData).compressed(using: .zlib) else { return nil }
        return output as Data
    }

    // MARK: - Injected JS

    /// Compatibility layer evaluated before the user script, modeled on
    /// KMusic's bridge (extract §4.2): window/module shims, atob/btoa
    /// polyfills, the hybrid-body `lx.request` wrapper, Promise zlib
    /// wrappers over the native base64 primitives, and the CeruMusic shim.
    private static let bootstrapJS = """
    window = globalThis;
    window.lx = lx;
    globalThis.console = {
        log: function() { __lxConsoleLog(Array.prototype.map.call(arguments, String).join(' ')); },
        info: function() { __lxConsoleLog(Array.prototype.map.call(arguments, String).join(' ')); },
        warn: function() { __lxConsoleLog(Array.prototype.map.call(arguments, String).join(' ')); },
        error: function() { __lxConsoleLog(Array.prototype.map.call(arguments, String).join(' ')); },
        debug: function() { __lxConsoleLog(Array.prototype.map.call(arguments, String).join(' ')); }
    };
    if (typeof atob === 'undefined') {
        globalThis.atob = function(str) {
            var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=';
            var output = '';
            str = String(str).replace(/=+$/, '');
            if (str.length % 4 == 1) {
                throw new Error("'atob' failed: The string to be decoded is not correctly encoded.");
            }
            for (var bc = 0, bs = 0, buffer, i = 0;
                buffer = str.charAt(i++);
                ~buffer && (bs = bc % 4 ? bs * 64 + buffer : buffer,
                bc++ % 4) ? output += String.fromCharCode(255 & bs >> (-2 * bc & 6)) : 0
            ) {
                buffer = chars.indexOf(buffer);
            }
            return output;
        };
    }
    if (typeof btoa === 'undefined') {
        globalThis.btoa = function(str) {
            var chars = 'ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/=';
            var output = '';
            str = String(str);
            for (var block, charCode, idx = 0, map = chars;
                 str.charAt(idx | 0) || (map = '=', idx % 1);
                 output += map.charAt(63 & block >> 8 - idx % 1 * 8)) {
                charCode = str.charCodeAt(idx += 3 / 4);
                if (charCode > 0xFF) {
                    throw new Error("'btoa' failed: The string to be encoded contains characters outside of the Latin1 range.");
                }
                block = block << 8 | charCode;
            }
            return output;
        };
    }
    globalThis.module = { exports: {} };
    globalThis.exports = globalThis.module.exports;
    (function() {
        const __nativeRequest = lx.request;
        lx.request = function(url, options, callback) {
            return __nativeRequest(url, options, function(err, resp) {
                try {
                    if (!err && resp && typeof resp === 'object' && typeof resp.body === 'string') {
                        const raw = resp.body;
                        const first = raw.replace(/^\\s+/, '').charAt(0);
                        if (first === '{' || first === '[') {
                            try {
                                const parsed = JSON.parse(raw);
                                if (parsed && typeof parsed === 'object') {
                                    const hybrid = new String(raw);
                                    Object.assign(hybrid, parsed);
                                    hybrid.raw = raw;
                                    hybrid.text = raw;
                                    resp.body = hybrid;
                                    if (resp.text == null) resp.text = raw;
                                    if (resp.json == null) resp.json = parsed;
                                    if (resp.data == null) resp.data = parsed;
                                }
                            } catch (_) {}
                        }
                    }
                } catch (_) {}
                callback(err, resp);
            });
        };
    })();
    (function() {
        function bytesToB64(bytes) {
            var bin = '';
            var chunk = 0x8000;
            for (var i = 0; i < bytes.length; i += chunk) {
                bin += String.fromCharCode.apply(null, bytes.subarray(i, i + chunk));
            }
            return btoa(bin);
        }
        function inputToB64(input) {
            if (typeof input === 'string') {
                var bytes = new Uint8Array(input.length);
                for (var i = 0; i < input.length; i++) bytes[i] = input.charCodeAt(i) & 0xff;
                return bytesToB64(bytes);
            }
            if (input instanceof Uint8Array) return bytesToB64(input);
            if (input instanceof ArrayBuffer) return bytesToB64(new Uint8Array(input));
            if (ArrayBuffer.isView(input)) return bytesToB64(new Uint8Array(input.buffer, input.byteOffset, input.byteLength));
            return bytesToB64(new Uint8Array(input));
        }
        function b64ToString(b64) {
            var bin = atob(b64);
            try {
                return decodeURIComponent(bin.split('').map(function(c) {
                    return '%' + ('00' + c.charCodeAt(0).toString(16)).slice(-2);
                }).join(''));
            } catch (e) { return bin; }
        }
        lx.utils.zlib.inflate = function(buf) {
            return new Promise(function(resolve, reject) {
                try {
                    var out = lx.utils.zlib._inflateB64(inputToB64(buf));
                    if (out == null) reject(new Error('Inflate failed'));
                    else resolve(b64ToString(out));
                } catch (e) { reject(e); }
            });
        };
        lx.utils.zlib.deflate = function(buf) {
            return new Promise(function(resolve, reject) {
                try {
                    var out = lx.utils.zlib._deflateB64(inputToB64(buf));
                    if (out == null) reject(new Error('Deflate failed'));
                    else resolve(b64ToString(out));
                } catch (e) { reject(e); }
            });
        };
    })();
    (function() {
        // JavaScriptCore provides no timers; the native side arms real
        // dispatch timers and calls __lxTimerFired back on the engine
        // queue. Callbacks live here so clearTimeout/clearInterval can
        // drop them without a native round trip per fire.
        var __timerCallbacks = {};
        var __nextTimerID = 1;
        globalThis.__lxTimerFired = function(id) {
            var entry = __timerCallbacks[id];
            if (!entry) return;
            if (!entry.repeat) delete __timerCallbacks[id];
            entry.fn.apply(undefined, entry.args);
        };
        function __arm(fn, ms, repeat, args) {
            var id = __nextTimerID++;
            __timerCallbacks[id] = { fn: fn, args: args, repeat: repeat };
            __lxNativeSetTimer(id, Math.max(0, Number(ms) || 0), repeat);
            return id;
        }
        globalThis.setTimeout = function(fn, ms) {
            return __arm(fn, ms, false, Array.prototype.slice.call(arguments, 2));
        };
        globalThis.setInterval = function(fn, ms) {
            return __arm(fn, ms, true, Array.prototype.slice.call(arguments, 2));
        };
        function __clearTimer(id) {
            if (__timerCallbacks[id]) {
                delete __timerCallbacks[id];
                __lxNativeClearTimer(id);
            }
        }
        globalThis.clearTimeout = __clearTimer;
        globalThis.clearInterval = __clearTimer;
    })();
    (function() {
        globalThis.cerumusic = globalThis.cerumusic || {};
        globalThis.cerumusic.request = function(url, options) {
            return new Promise((resolve, reject) => {
                try {
                    lx.request(url, options || { method: 'GET' }, (err, resp) => {
                        if (err) reject(err);
                        else resolve(resp);
                    });
                } catch (e) { reject(e); }
            });
        };
        globalThis.cerumusic.NoticeCenter = function() {};
    })();
    """

    /// Adapter evaluated after the user script: maps `module.exports`-style
    /// sources (`{ sources, musicUrl }`) onto the `lx` event protocol.
    /// Verbatim in behavior to KMusic's bridge (extract §4.3).
    private static let moduleExportsAdapterJS = """
    (function() {
        try {
            const exp = globalThis.module && globalThis.module.exports;
            if (!exp || typeof exp.musicUrl !== 'function' || !exp.sources) return;
            const pluginInfo = exp.pluginInfo || {};
            const sources = exp.sources || {};
            const mapped = {};
            for (const id of Object.keys(sources)) {
                const s = sources[id];
                if (!s || typeof s !== 'object') continue;
                const q = Array.isArray(s.qualitys) ? s.qualitys : [];
                mapped[id] = {
                    name: (pluginInfo.name ? (pluginInfo.name + ' - ') : '') + (s.name || id),
                    type: 'music',
                    actions: ['musicUrl'],
                    qualitys: q,
                };
            }
            if (Object.keys(mapped).length) {
                lx.send('inited', { sources: mapped });
            }
            lx.on('request', ({ action, source, info }) => {
                if (action !== 'musicUrl') return;
                const quality = info && info.type;
                const musicInfo = (info && info.musicInfo) || {};
                return Promise.resolve(exp.musicUrl(source, musicInfo, quality)).then(res => {
                    if (typeof res === 'string') return res;
                    if (res && typeof res.url === 'string') return res.url;
                    return '';
                });
            });
        } catch (e) {}
    })();
    """
}

/// Owns the engines for all enabled scripts and rebuilds them whenever the
/// source store changes.
final class LXEngineManager {
    static let shared = LXEngineManager()

    private let log = Logger(subsystem: "sb.moe.imusic", category: "lx-engine")
    private var engines: [LXJSEngine] = []
    private var builtGeneration: Int?
    private let buildLock = NSLock()

    private init() {}

    /// All sources registered by any loaded script, keyed by platform id.
    func registeredSources() async -> [String: LXRegisteredSource] {
        var merged: [String: LXRegisteredSource] = [:]
        for engine in await currentEngines() {
            for (id, source) in engine.registeredSources { merged[id] = source }
        }
        return merged
    }

    /// The first recorded failure across all engines, for diagnostics.
    func lastFailureReason() async -> String? {
        for engine in await currentEngines() {
            if let error = engine.lastError { return error }
        }
        return nil
    }

    func resolveMusicURL(source: String, musicInfo: [String: Any], quality: String) async -> String? {
        let engines = await currentEngines()
        guard !engines.isEmpty else { return nil }
        // Scripts that declared the source first, then any other script —
        // some sources register lazily or under a shared handler.
        let declared = engines.filter { $0.registeredSources[source] != nil }
        let rest = engines.filter { $0.registeredSources[source] == nil }
        for engine in declared + rest {
            if let url = await engine.resolveMusicURL(source: source, musicInfo: musicInfo, quality: quality),
               !url.isEmpty {
                return url
            }
        }
        return nil
    }

    private func currentEngines() async -> [LXJSEngine] {
        let store = await MainActor.run { LXSourceStore.shared }
        let (scripts, generation) = await MainActor.run {
            (store.enabledScripts, store.generation)
        }
        buildLock.lock()
        defer { buildLock.unlock() }
        if builtGeneration == generation { return engines }
        engines = scripts.map(LXJSEngine.init)
        builtGeneration = generation
        log.info("LX engines rebuilt: \(self.engines.count, privacy: .public) script(s)")
        return engines
    }
}
