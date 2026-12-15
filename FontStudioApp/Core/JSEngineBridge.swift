import Foundation
import JavaScriptCore

// MARK: - Data Models

struct SubfontMeta: Identifiable, Hashable {
    let id: Int
    let index: Int
    let family: String
    let subfamily: String
    let fullName: String
    let psName: String
    let upm: Int
    let glyphCount: Int
    let outlineFormat: String
    let tableCount: Int
    let weightClass: Int
    let weightLabel: String
    let avgCharWidth: Int
    let ascender: Int
    let descender: Int
    let lineGap: Int
    let capHeight: Int
    let xHeight: Int
    let italicAngle: Double
}

struct FontMetadataResult {
    let filename: String
    let isTTC: Bool
    let fontCount: Int
    let fonts: [SubfontMeta]
}

struct ScaleResult {
    let data: Data
    let isTTC: Bool
    let subfontCount: Int
    let numGlyphs: Int
    let avgWRatio: Double
    let avgHRatio: Double
    let elapsed: Double
}

struct DigitResult {
    let data: Data
    let isTTC: Bool
    let subfontCount: Int
    let digitCount: Int
    let avgWRatio: Double
    let avgHRatio: Double
    let elapsed: Double
}

struct SplitFontItem: Identifiable {
    let id = UUID()
    let index: Int
    let name: String
    let fullName: String
    let family: String
    let subfamily: String
    let data: Data
}

struct GlyphInspectInfo {
    let found: Bool
    let code: Int
    let char: String
    let gid: Int
    let upm: Int
    let aw: Int
    let lsb: Int
    let isComposite: Bool
    let contours: Int
    let bbox: [Int]
}

struct GlyphTransformParams {
    var scalePct: Double = 100
    var boldDelta: Double = 0
    var roundness: Double = 0
    var xOffset: Int = 0
    var yOffset: Int = 0
    var slantDeg: Double = 0
    var spacingDelta: Int = 0
    var flipH: Bool = false
    var flipV: Bool = false
}

struct GlyphModResult {
    let data: Data
    let isTTC: Bool
    let subfontCount: Int
    let description: String
    let sampleText: String
    let fileTag: String
    let elapsed: Double
}

struct SubfontInspectReport: Identifiable {
    let id: Int
    let index: Int
    let status: String
    let tableCount: Int
    let missingTables: [String]
    let outlineFormat: String
    let isVariable: Bool
    let hasHinting: Bool
    let hasColor: Bool
    let compositeCount: Int
}

struct DeepInspectResult {
    let isTTC: Bool
    let subfontCount: Int
    let sha256: String
    let meta: FontMetadataResult
    let subReports: [SubfontInspectReport]
}

struct MixFontsOptions {
    var replaceLatin: Bool = true
    var replaceDigits: Bool = true
    var replacePunct: Bool = true
    var replaceFullwidth: Bool = false
    var scalePct: Double = 100
    var yOffset: Int = 0
}

struct MixFontsResult {
    let data: Data
    let isTTC: Bool
    let subfontCount: Int
    let replacedCount: Int
    let elapsed: Double
}

struct FontNameMetadata {
    var isTTC: Bool = false
    var subfontCount: Int = 1
    var family: String = ""
    var subfamily: String = "Regular"
    var fullName: String = ""
    var psName: String = ""
    var version: String = "Version 1.000"
    var copyright: String = ""
}

struct RenameFontResult {
    let data: Data
    let isTTC: Bool
    let subfontCount: Int
    let family: String
    let fullName: String
    let elapsed: Double
}

struct MissingCharItem: Identifiable, Hashable {
    let id = UUID()
    let char: String
    let codeHex: String
}

struct MissingCharsResult {
    let totalUnique: Int
    let presentCount: Int
    let missingCount: Int
    let coveragePct: Double
    let missingChars: [MissingCharItem]
}

enum EngineError: LocalizedError {
    case engineNotLoaded
    case jsFailure(String)

    var errorDescription: String? {
        switch self {
        case .engineNotLoaded:
            return "内置字体引擎 (tt_engine.js) 加载失败，请重新安装应用。"
        case .jsFailure(let msg):
            return msg
        }
    }
}

// MARK: - JavaScriptCore Thread-Safe Engine Bridge

final class JSEngineBridge {
    static let shared = JSEngineBridge()

    private let queue = DispatchQueue(label: "com.fontstudio.jsengine", qos: .userInitiated)
    private var context: JSContext?
    private var engineObj: JSValue?

    private init() {}

    private func ensureEngine() throws -> (JSContext, JSValue) {
        if let ctx = context, let eng = engineObj, !eng.isUndefined {
            return (ctx, eng)
        }
        guard let url = Bundle.main.url(forResource: "tt_engine", withExtension: "js", subdirectory: "Engine")
                ?? Bundle.main.url(forResource: "tt_engine", withExtension: "js") else {
            throw EngineError.jsFailure("未找到内置引擎文件 Engine/tt_engine.js")
        }
        guard let script = try? String(contentsOf: url, encoding: .utf8) else {
            throw EngineError.jsFailure("读取内置引擎脚本失败")
        }

        guard let vm = JSVirtualMachine(), let ctx = JSContext(virtualMachine: vm) else {
            throw EngineError.jsFailure("JavaScriptCore 虚拟机初始化失败")
        }

        var loadError: String? = nil
        ctx.exceptionHandler = { _, exc in
            loadError = exc?.toString() ?? "JavaScript 运行异常"
        }
        ctx.evaluateScript(script)
        if let err = loadError {
            throw EngineError.jsFailure("引擎脚本执行异常: \(err)")
        }

        let engFromGlobal = ctx.objectForKeyedSubscript("TrueTypeEngine")
        let eng = (engFromGlobal != nil && !engFromGlobal!.isUndefined)
            ? engFromGlobal
            : ctx.evaluateScript("typeof TrueTypeEngine !== 'undefined' ? TrueTypeEngine : undefined")
        guard let validEng = eng, !validEng.isUndefined, !validEng.isNull else {
            throw EngineError.jsFailure("TrueTypeEngine 全局对象导出失败")
        }

        self.context = ctx
        self.engineObj = validEng
        return (ctx, validEng)
    }

    private func makeUint8Array(from data: Data, in context: JSContext) throws -> JSValue {
        let ctxRef = context.jsGlobalContextRef!
        var exc: JSValueRef? = nil
        guard let jsTyped = JSObjectMakeTypedArray(ctxRef, kJSTypedArrayTypeUint8Array, data.count, &exc), exc == nil else {
            throw EngineError.jsFailure("内存缓冲区分配失败 (\(data.count) bytes)")
        }
        if data.count > 0, let rawPtr = JSObjectGetTypedArrayBytesPtr(ctxRef, jsTyped, &exc), exc == nil {
            data.copyBytes(to: rawPtr.assumingMemoryBound(to: UInt8.self), count: data.count)
        }
        guard let val = JSValue(jsValueRef: jsTyped, in: context) else {
            throw EngineError.jsFailure("创建 Uint8Array 失败")
        }
        return val
    }

    private func makeArrayBuffer(from data: Data, in context: JSContext) throws -> JSValue {
        let u8 = try makeUint8Array(from: data, in: context)
        guard let buf = u8.forProperty("buffer"), !buf.isUndefined else {
            throw EngineError.jsFailure("获取 ArrayBuffer 失败")
        }
        return buf
    }

    private func extractData(from jsVal: JSValue?, in context: JSContext) throws -> Data {
        guard let jsVal = jsVal, !jsVal.isUndefined, !jsVal.isNull else {
            throw EngineError.jsFailure("引擎未返回有效二进制数据")
        }
        let ctxRef = context.jsGlobalContextRef!
        var exc: JSValueRef? = nil
        guard let objRef = JSValueToObject(ctxRef, jsVal.jsValueRef, &exc), exc == nil else {
            throw EngineError.jsFailure("引擎未返回有效二进制数据")
        }
        let len = JSObjectGetTypedArrayByteLength(ctxRef, objRef, &exc)
        guard exc == nil else {
            throw EngineError.jsFailure("读取二进制长度失败")
        }
        if len == 0 { return Data() }
        guard let ptr = JSObjectGetTypedArrayBytesPtr(ctxRef, objRef, &exc), exc == nil else {
            throw EngineError.jsFailure("读取二进制指针失败")
        }
        return Data(bytes: ptr, count: len)
    }

    private func invoke(_ method: String, args: [Any], in context: JSContext, engine: JSValue) throws -> JSValue {
        var lastError: String? = nil
        context.exception = nil
        context.exceptionHandler = { _, exc in
            lastError = exc?.toString() ?? "未知引擎错误"
        }
        guard let fn = engine.forProperty(method), !fn.isUndefined else {
            throw EngineError.jsFailure("未找到引擎方法: \(method)")
        }
        let result = fn.call(withArguments: args)
        if let err = lastError {
            let cleaned = err.replacingOccurrences(of: "Error: ", with: "")
            throw EngineError.jsFailure(cleaned)
        }
        guard let res = result, !res.isUndefined, !res.isNull else {
            throw EngineError.jsFailure("引擎返回空结果")
        }
        return res
    }

    private func runAsync<T>(_ work: @escaping () throws -> T) async throws -> T {
        try await withCheckedThrowingContinuation { continuation in
            queue.async {
                do {
                    let result = try work()
                    continuation.resume(returning: result)
                } catch {
                    continuation.resume(throwing: error)
                }
            }
        }
    }

    // MARK: - Public Async Operations

    func parseMetadata(data: Data, filename: String) async throws -> FontMetadataResult {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("parseMetadata", args: [ab, filename], in: ctx, engine: eng)
            return self.decodeMetadata(res, fallbackName: filename)
        }
    }

    private func decodeMetadata(_ val: JSValue, fallbackName: String) -> FontMetadataResult {
        let isTTC = val.forProperty("isTTC")?.toBool() ?? false
        let fontCount = Int(val.forProperty("fontCount")?.toInt32() ?? 0)
        var fonts: [SubfontMeta] = []
        if let arr = val.forProperty("fonts") {
            let len = Int(arr.forProperty("length")?.toInt32() ?? 0)
            for i in 0..<len {
                if let f = arr.atIndex(i) {
                    let idx = Int(f.forProperty("index")?.toInt32() ?? Int32(i))
                    fonts.append(SubfontMeta(
                        id: idx,
                        index: idx,
                        family: f.forProperty("family")?.toString() ?? "Font",
                        subfamily: f.forProperty("subfamily")?.toString() ?? "Regular",
                        fullName: f.forProperty("fullName")?.toString() ?? "Font",
                        psName: f.forProperty("psName")?.toString() ?? "",
                        upm: Int(f.forProperty("upm")?.toInt32() ?? 1000),
                        glyphCount: Int(f.forProperty("glyphCount")?.toInt32() ?? 0),
                        outlineFormat: f.forProperty("outlineFormat")?.toString() ?? "TrueType",
                        tableCount: Int(f.forProperty("tableCount")?.toInt32() ?? 0),
                        weightClass: Int(f.forProperty("weightClass")?.toInt32() ?? 400),
                        weightLabel: f.forProperty("weightLabel")?.toString() ?? "Regular 常规",
                        avgCharWidth: Int(f.forProperty("avgCharWidth")?.toInt32() ?? 0),
                        ascender: Int(f.forProperty("ascender")?.toInt32() ?? 800),
                        descender: Int(f.forProperty("descender")?.toInt32() ?? -200),
                        lineGap: Int(f.forProperty("lineGap")?.toInt32() ?? 0),
                        capHeight: Int(f.forProperty("capHeight")?.toInt32() ?? 0),
                        xHeight: Int(f.forProperty("xHeight")?.toInt32() ?? 0),
                        italicAngle: f.forProperty("italicAngle")?.toDouble() ?? 0
                    ))
                }
            }
        }
        return FontMetadataResult(filename: fallbackName, isTTC: isTTC, fontCount: fontCount, fonts: fonts)
    }

    func previewTTFData(from fontData: Data) async throws -> Data {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: fontData, in: ctx)
            let res = try self.invoke("previewBytesForCoreText", args: [ab], in: ctx, engine: eng)
            return try self.extractData(from: res, in: ctx)
        }
    }

    func sha256(data: Data) async throws -> String {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let u8 = try self.makeUint8Array(from: data, in: ctx)
            let res = try self.invoke("sha256Hex", args: [u8], in: ctx, engine: eng)
            return res.toString() ?? ""
        }
    }

    func mergeTTFsToTTC(buffers: [Data], shareTables: Bool) async throws -> Data {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            var jsBufs: [JSValue] = []
            for d in buffers {
                jsBufs.append(try self.makeArrayBuffer(from: d, in: ctx))
            }
            let res = try self.invoke("mergeTTFBuffersToTTC", args: [jsBufs, shareTables], in: ctx, engine: eng)
            return try self.extractData(from: res, in: ctx)
        }
    }

    func splitTTC(data: Data, selectedIndices: [Int]? = nil) async throws -> [SplitFontItem] {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let args: [Any] = selectedIndices != nil ? [ab, selectedIndices!] : [ab]
            let res = try self.invoke("splitTTC", args: args, in: ctx, engine: eng)
            let len = Int(res.forProperty("length")?.toInt32() ?? 0)
            var items: [SplitFontItem] = []
            for i in 0..<len {
                if let obj = res.atIndex(i), let bytesVal = obj.forProperty("bytes") {
                    let itemData = try self.extractData(from: bytesVal, in: ctx)
                    items.append(SplitFontItem(
                        index: Int(obj.forProperty("index")?.toInt32() ?? Int32(i)),
                        name: obj.forProperty("name")?.toString() ?? "Subfont_\(i+1).ttf",
                        fullName: obj.forProperty("fullName")?.toString() ?? "Subfont \(i+1)",
                        family: obj.forProperty("family")?.toString() ?? "Font",
                        subfamily: obj.forProperty("subfamily")?.toString() ?? "Regular",
                        data: itemData
                    ))
                }
            }
            return items
        }
    }

    func buildZip(items: [(name: String, data: Data)]) async throws -> Data {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            guard let jsArray = JSValue(newArrayIn: ctx) else {
                throw EngineError.jsFailure("创建数组失败")
            }
            for (idx, item) in items.enumerated() {
                guard let obj = JSValue(newObjectIn: ctx) else { continue }
                obj.setValue(item.name, forProperty: "name")
                obj.setValue(try self.makeUint8Array(from: item.data, in: ctx), forProperty: "bytes")
                jsArray.setValue(obj, at: idx)
            }
            let res = try self.invoke("buildStoreZip", args: [jsArray], in: ctx, engine: eng)
            return try self.extractData(from: res, in: ctx)
        }
    }

    func scaleFont(data: Data, factor: Double, extraSpacing: Int, weightDelta: Double = 0, yOffset: Int = 0, roundness: Double = 0) async throws -> ScaleResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("scaleFont", args: [ab, factor, extraSpacing, weightDelta, yOffset, roundness], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            return ScaleResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                numGlyphs: Int(res.forProperty("numGlyphs")?.toInt32() ?? 0),
                avgWRatio: res.forProperty("avgWRatio")?.toDouble() ?? factor,
                avgHRatio: res.forProperty("avgHRatio")?.toDouble() ?? factor,
                elapsed: CFAbsoluteTimeGetCurrent() - t0
            )
        }
    }

    func modifyDigits(data: Data, sizeFactor: Double, weightDelta: Double, spacingDelta: Int, roundness: Double = 0) async throws -> DigitResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("modifyDigits", args: [ab, sizeFactor, weightDelta, spacingDelta, roundness], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            return DigitResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                digitCount: Int(res.forProperty("digitCount")?.toInt32() ?? 0),
                avgWRatio: res.forProperty("avgWRatio")?.toDouble() ?? sizeFactor,
                avgHRatio: res.forProperty("avgHRatio")?.toDouble() ?? sizeFactor,
                elapsed: CFAbsoluteTimeGetCurrent() - t0
            )
        }
    }

    func inspectGlyph(data: Data, charInput: String) async throws -> GlyphInspectInfo {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("inspectGlyph", args: [ab, charInput], in: ctx, engine: eng)
            var bbox: [Int] = [0, 0, 0, 0]
            if let arr = res.forProperty("bbox"), !arr.isUndefined {
                bbox = (0..<4).map { Int(arr.atIndex($0)?.toInt32() ?? 0) }
            }
            return GlyphInspectInfo(
                found: res.forProperty("found")?.toBool() ?? false,
                code: Int(res.forProperty("code")?.toInt32() ?? 0),
                char: res.forProperty("char")?.toString() ?? charInput,
                gid: Int(res.forProperty("gid")?.toInt32() ?? 0),
                upm: Int(res.forProperty("upm")?.toInt32() ?? 1000),
                aw: Int(res.forProperty("aw")?.toInt32() ?? 0),
                lsb: Int(res.forProperty("lsb")?.toInt32() ?? 0),
                isComposite: res.forProperty("isComposite")?.toBool() ?? false,
                contours: Int(res.forProperty("contours")?.toInt32() ?? 0),
                bbox: bbox
            )
        }
    }

    func transformSingleGlyph(data: Data, charInput: String, params: GlyphTransformParams) async throws -> GlyphModResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let jsParams: [String: Any] = [
                "scalePct": params.scalePct,
                "boldDelta": params.boldDelta,
                "roundness": params.roundness,
                "xOffset": params.xOffset,
                "yOffset": params.yOffset,
                "slantDeg": params.slantDeg,
                "spacingDelta": params.spacingDelta,
                "flipH": params.flipH,
                "flipV": params.flipV
            ]
            let res = try self.invoke("transformSingleGlyphInFont", args: [ab, charInput, jsParams], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            let summary = res.forProperty("summary")
            let ch = summary?.forProperty("char")?.toString() ?? charInput
            let gid = Int(summary?.forProperty("gid")?.toInt32() ?? 0)
            let pts = Int(summary?.forProperty("points")?.toInt32() ?? 0)
            let elapsed = CFAbsoluteTimeGetCurrent() - t0
            return GlyphModResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                description: "已修改「\(ch)」(GID #\(gid) · \(pts) 点) | 缩放 \(Int(params.scalePct))% · 粗细 \(params.boldDelta >= 0 ? "+" : "")\(Int(params.boldDelta)) · 圆润 \(Int(params.roundness))% · 斜体 \(Int(params.slantDeg))°",
                sampleText: "\(ch) \(ch) · 永 A 0 8",
                fileTag: "单字_\(ch)",
                elapsed: elapsed
            )
        }
    }

    func cloneGlyph(data: Data, srcChar: String, dstChar: String) async throws -> GlyphModResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("cloneGlyphInFont", args: [ab, srcChar, dstChar], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            let sCh = res.forProperty("srcChar")?.toString() ?? srcChar
            let dCh = res.forProperty("dstChar")?.toString() ?? dstChar
            let elapsed = CFAbsoluteTimeGetCurrent() - t0
            return GlyphModResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                description: "已将源字符「\(sCh)」的轮廓与进宽无损复制覆盖给「\(dCh)」",
                sampleText: "源:\(sCh) ➔ 目标:\(dCh) \(dCh)",
                fileTag: "克隆_\(sCh)到\(dCh)",
                elapsed: elapsed
            )
        }
    }

    func applyImageMask(data: Data, charInput: String, mask: Data, width: Int, height: Int, paddingPct: Double, simplifyEps: Double) async throws -> GlyphModResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let jsMask = try self.makeUint8Array(from: mask, in: ctx)
            let opts: [String: Any] = ["paddingPct": paddingPct, "simplifyEps": simplifyEps]
            let res = try self.invoke("applyImageMaskToFont", args: [ab, charInput, jsMask, width, height, opts], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            let st = res.forProperty("stats")
            let ch = st?.forProperty("char")?.toString() ?? charInput
            let gid = Int(st?.forProperty("gid")?.toInt32() ?? 0)
            let contours = Int(st?.forProperty("contours")?.toInt32() ?? 0)
            let points = Int(st?.forProperty("points")?.toInt32() ?? 0)
            let elapsed = CFAbsoluteTimeGetCurrent() - t0
            return GlyphModResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                description: "图片已矢量化写入「\(ch)」(GID #\(gid)) · \(contours) 条闭合轮廓 / \(points) 个矢量点",
                sampleText: "\(ch) \(ch) \(ch)",
                fileTag: "图片转字形_\(ch)",
                elapsed: elapsed
            )
        }
    }

    func deepInspect(data: Data, filename: String) async throws -> DeepInspectResult {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let metaVal = try self.invoke("parseMetadata", args: [ab, filename], in: ctx, engine: eng)
            let meta = self.decodeMetadata(metaVal, fallbackName: filename)
            let deep = try self.invoke("deepInspect", args: [ab], in: ctx, engine: eng)
            let sha256 = deep.forProperty("sha256")?.toString() ?? ""
            var reports: [SubfontInspectReport] = []
            if let arr = deep.forProperty("subReports") {
                let len = Int(arr.forProperty("length")?.toInt32() ?? 0)
                for i in 0..<len {
                    if let r = arr.atIndex(i) {
                        var missing: [String] = []
                        if let mArr = r.forProperty("missingTables") {
                            let mLen = Int(mArr.forProperty("length")?.toInt32() ?? 0)
                            for k in 0..<mLen {
                                if let s = mArr.atIndex(k)?.toString() { missing.append(s) }
                            }
                        }
                        let idx = Int(r.forProperty("index")?.toInt32() ?? Int32(i))
                        reports.append(SubfontInspectReport(
                            id: idx,
                            index: idx,
                            status: r.forProperty("status")?.toString() ?? "PASSED",
                            tableCount: Int(r.forProperty("tableCount")?.toInt32() ?? 0),
                            missingTables: missing,
                            outlineFormat: r.forProperty("outlineFormat")?.toString() ?? "TrueType",
                            isVariable: r.forProperty("isVariable")?.toBool() ?? false,
                            hasHinting: r.forProperty("hasHinting")?.toBool() ?? false,
                            hasColor: r.forProperty("hasColor")?.toBool() ?? false,
                            compositeCount: Int(r.forProperty("compositeCount")?.toInt32() ?? 0)
                        ))
                    }
                }
            }
            return DeepInspectResult(
                isTTC: deep.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(deep.forProperty("subfontCount")?.toInt32() ?? 1),
                sha256: sha256,
                meta: meta,
                subReports: reports
            )
        }
    }

    func mixFonts(mainData: Data, auxData: Data, options: MixFontsOptions) async throws -> MixFontsResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let mainAB = try self.makeArrayBuffer(from: mainData, in: ctx)
            let auxAB = try self.makeArrayBuffer(from: auxData, in: ctx)
            let jsOpts: [String: Any] = [
                "replaceLatin": options.replaceLatin,
                "replaceDigits": options.replaceDigits,
                "replacePunct": options.replacePunct,
                "replaceFullwidth": options.replaceFullwidth,
                "scalePct": options.scalePct,
                "yOffset": options.yOffset
            ]
            let res = try self.invoke("mixFonts", args: [mainAB, auxAB, jsOpts], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            return MixFontsResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                replacedCount: Int(res.forProperty("replacedCount")?.toInt32() ?? 0),
                elapsed: CFAbsoluteTimeGetCurrent() - t0
            )
        }
    }

    func getFontNames(data: Data) async throws -> FontNameMetadata {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("getFontNames", args: [ab], in: ctx, engine: eng)
            return FontNameMetadata(
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                family: res.forProperty("family")?.toString() ?? "",
                subfamily: res.forProperty("subfamily")?.toString() ?? "Regular",
                fullName: res.forProperty("fullName")?.toString() ?? "",
                psName: res.forProperty("psName")?.toString() ?? "",
                version: res.forProperty("version")?.toString() ?? "Version 1.000",
                copyright: res.forProperty("copyright")?.toString() ?? ""
            )
        }
    }

    func editFontMetadata(data: Data, meta: FontNameMetadata) async throws -> RenameFontResult {
        try await runAsync {
            let t0 = CFAbsoluteTimeGetCurrent()
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let jsMeta: [String: Any] = [
                "family": meta.family,
                "subfamily": meta.subfamily,
                "fullName": meta.fullName,
                "psName": meta.psName,
                "version": meta.version,
                "copyright": meta.copyright
            ]
            let res = try self.invoke("editFontMetadata", args: [ab, jsMeta], in: ctx, engine: eng)
            let outData = try self.extractData(from: res.forProperty("bytes"), in: ctx)
            return RenameFontResult(
                data: outData,
                isTTC: res.forProperty("isTTC")?.toBool() ?? false,
                subfontCount: Int(res.forProperty("subfontCount")?.toInt32() ?? 1),
                family: res.forProperty("family")?.toString() ?? meta.family,
                fullName: res.forProperty("fullName")?.toString() ?? meta.fullName,
                elapsed: CFAbsoluteTimeGetCurrent() - t0
            )
        }
    }

    func checkMissingChars(data: Data, text: String) async throws -> MissingCharsResult {
        try await runAsync {
            let (ctx, eng) = try self.ensureEngine()
            let ab = try self.makeArrayBuffer(from: data, in: ctx)
            let res = try self.invoke("checkMissingChars", args: [ab, text], in: ctx, engine: eng)
            var missing: [MissingCharItem] = []
            if let arr = res.forProperty("missingChars") {
                let len = Int(arr.forProperty("length")?.toInt32() ?? 0)
                for i in 0..<len {
                    if let item = arr.atIndex(i) {
                        missing.append(MissingCharItem(
                            char: item.forProperty("char")?.toString() ?? "?",
                            codeHex: item.forProperty("codeHex")?.toString() ?? ""
                        ))
                    }
                }
            }
            return MissingCharsResult(
                totalUnique: Int(res.forProperty("totalUnique")?.toInt32() ?? 0),
                presentCount: Int(res.forProperty("presentCount")?.toInt32() ?? 0),
                missingCount: Int(res.forProperty("missingCount")?.toInt32() ?? 0),
                coveragePct: res.forProperty("coveragePct")?.toDouble() ?? 100.0,
                missingChars: missing
            )
        }
    }
}
