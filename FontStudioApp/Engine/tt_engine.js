// ============================================================================
// Font Studio v3.0.0 Native · 全功能工业级纯 JS TrueType/OpenType (TTF & TTC) 引擎
// 与桌面 Python 版 font_scaler / digit_modifier / glyph_modifier / font_converter 100% 对齐：
// 1. 全量物理轮廓缩放 (glyf/loca/hmtx/vmtx/hhea/OS/2/head + Hinting清洗 + TTC表共享)
// 2. 数字深度微调 (0-9 及 120+ 变体 · 法向量物理膨胀 True Dilation)
// 3. 单字深度微调 (复合字形扁平化 · 独立缩放/粗细/偏移/水平垂直翻转/进宽)
// 4. 字符轮廓克隆替换 (将源字符轮廓与进宽无损复制给目标字符)
// 5. 图片转矢量字形 (Dual-Grid 边界追踪 + RDP 简化 + TrueType 多轮廓写入)
// 6. 批量按家族智能归类合并 TTC (Mode E) + 纯 JS SHA-256 指纹 + 高级体检
// ============================================================================
var TrueTypeEngine = (function () {
    "use strict";

    // ------------------------------------------------------------------------
    // Pure JS SHA-256 (100% offline, works under file:// WKWebView without crypto.subtle)
    // ------------------------------------------------------------------------
    const SHA256_K = new Uint32Array([
        0x428a2f98,0x71374491,0xb5c0fbcf,0xe9b5dba5,0x3956c25b,0x59f111f1,0x923f82a4,0xab1c5ed5,
        0xd807aa98,0x12835b01,0x243185be,0x550c7dc3,0x72be5d74,0x80deb1fe,0x9bdc06a7,0xc19bf174,
        0xe49b69c1,0xefbe4786,0x0fc19dc6,0x240ca1cc,0x2de92c6f,0x4a7484aa,0x5cb0a9dc,0x76f988da,
        0x983e5152,0xa831c66d,0xb00327c8,0xbf597fc7,0xc6e00bf3,0xd5a79147,0x06ca6351,0x14292967,
        0x27b70a85,0x2e1b2138,0x4d2c6dfc,0x53380d13,0x650a7354,0x766a0abb,0x81c2c92e,0x92722c85,
        0xa2bfe8a1,0xa81a664b,0xc24b8b70,0xc76c51a3,0xd192e819,0xd6990624,0xf40e3585,0x106aa070,
        0x19a4c116,0x1e376c08,0x2748774c,0x34b0bcb5,0x391c0cb3,0x4ed8aa4a,0x5b9cca4f,0x682e6ff3,
        0x748f82ee,0x78a5636f,0x84c87814,0x8cc70208,0x90befffa,0xa4506ceb,0xbef9a3f7,0xc67178f2
    ]);

    function sha256Hex(dataOrBuf) {
        const bytes = dataOrBuf instanceof Uint8Array ? dataOrBuf : new Uint8Array(dataOrBuf);
        const len = bytes.length;
        const bitLenHi = Math.floor((len * 8) / 0x100000000);
        const bitLenLo = (len * 8) >>> 0;
        const paddedLen = ((len + 9 + 63) & ~63);
        const padded = new Uint8Array(paddedLen);
        padded.set(bytes, 0);
        padded[len] = 0x80;
        const pv = new DataView(padded.buffer);
        pv.setUint32(paddedLen - 8, bitLenHi, false);
        pv.setUint32(paddedLen - 4, bitLenLo, false);

        let h0 = 0x6a09e667, h1 = 0xbb67ae85, h2 = 0x3c6ef372, h3 = 0xa54ff53a;
        let h4 = 0x510e527f, h5 = 0x9b05688c, h6 = 0x1f83d9ab, h7 = 0x5be0cd19;
        const w = new Uint32Array(64);

        for (let off = 0; off < paddedLen; off += 64) {
            for (let i = 0; i < 16; i++) w[i] = pv.getUint32(off + i * 4, false);
            for (let i = 16; i < 64; i++) {
                const s0 = ((w[i-15] >>> 7) | (w[i-15] << 25)) ^ ((w[i-15] >>> 18) | (w[i-15] << 14)) ^ (w[i-15] >>> 3);
                const s1 = ((w[i-2] >>> 17) | (w[i-2] << 15)) ^ ((w[i-2] >>> 19) | (w[i-2] << 13)) ^ (w[i-2] >>> 10);
                w[i] = (w[i-16] + s0 + w[i-7] + s1) >>> 0;
            }
            let a = h0, b = h1, c = h2, d = h3, e = h4, f = h5, g = h6, h = h7;
            for (let i = 0; i < 64; i++) {
                const S1 = ((e >>> 6) | (e << 26)) ^ ((e >>> 11) | (e << 21)) ^ ((e >>> 25) | (e << 7));
                const ch = (e & f) ^ ((~e) & g);
                const temp1 = (h + S1 + ch + SHA256_K[i] + w[i]) >>> 0;
                const S0 = ((a >>> 2) | (a << 30)) ^ ((a >>> 13) | (a << 19)) ^ ((a >>> 22) | (a << 10));
                const maj = (a & b) ^ (a & c) ^ (b & c);
                const temp2 = (S0 + maj) >>> 0;
                h = g; g = f; f = e; e = (d + temp1) >>> 0;
                d = c; c = b; b = a; a = (temp1 + temp2) >>> 0;
            }
            h0 = (h0 + a) >>> 0; h1 = (h1 + b) >>> 0; h2 = (h2 + c) >>> 0; h3 = (h3 + d) >>> 0;
            h4 = (h4 + e) >>> 0; h5 = (h5 + f) >>> 0; h6 = (h6 + g) >>> 0; h7 = (h7 + h) >>> 0;
        }
        return [h0,h1,h2,h3,h4,h5,h6,h7].map(x => x.toString(16).padStart(8, "0")).join("");
    }

    function calcChecksum(bytes) {
        const len = bytes.byteLength;
        const view = new DataView(bytes.buffer, bytes.byteOffset, len);
        let sum = 0;
        const nLongs = Math.floor(len / 4);
        for (let i = 0; i < nLongs; i++) {
            sum = (sum + view.getUint32(i * 4, false)) >>> 0;
        }
        const rem = len % 4;
        if (rem > 0) {
            let tail = 0;
            for (let k = 0; k < rem; k++) {
                tail |= bytes[nLongs * 4 + k] << (24 - k * 8);
            }
            sum = (sum + (tail >>> 0)) >>> 0;
        }
        return sum >>> 0;
    }

    function readTag(view, offset) {
        return String.fromCharCode(
            view.getUint8(offset),
            view.getUint8(offset + 1),
            view.getUint8(offset + 2),
            view.getUint8(offset + 3)
        );
    }

    function writeTag(view, offset, tag) {
        for (let i = 0; i < 4; i++) {
            view.setUint8(offset + i, tag.charCodeAt(i));
        }
    }

    function parseSfntDirectory(buffer, fontOffset) {
        const view = new DataView(buffer);
        const sfntVersion = view.getUint32(fontOffset, false);
        const numTables = view.getUint16(fontOffset + 4, false);
        const tables = {};
        for (let i = 0; i < numTables; i++) {
            const pos = fontOffset + 12 + i * 16;
            const tag = readTag(view, pos);
            const checkSum = view.getUint32(pos + 4, false);
            const offset = view.getUint32(pos + 8, false);
            const length = view.getUint32(pos + 12, false);
            tables[tag] = {
                tag,
                checkSum,
                offset,
                length,
                bytes: new Uint8Array(buffer, offset, length)
            };
        }
        return { sfntVersion, tables };
    }

    function parseFontContainer(arrayBuffer) {
        const view = new DataView(arrayBuffer);
        const tag = readTag(view, 0);
        if (tag === "ttcf") {
            const major = view.getUint16(4, false);
            const minor = view.getUint16(6, false);
            const numFonts = view.getUint32(8, false);
            const subfonts = [];
            for (let i = 0; i < numFonts; i++) {
                const off = view.getUint32(12 + i * 4, false);
                subfonts.push(parseSfntDirectory(arrayBuffer, off));
            }
            return { isTTC: true, ttcMajor: major, ttcMinor: minor, subfonts };
        }
        return {
            isTTC: false,
            subfonts: [parseSfntDirectory(arrayBuffer, 0)]
        };
    }

    // ------------------------------------------------------------------------
    // Character / Unicode Resolution & cmap lookup (Format 4 + Format 12)
    // ------------------------------------------------------------------------
    function resolveCharToCode(charInput) {
        if (!charInput) return null;
        const s = String(charInput).trim();
        if (!s) return null;
        if (/^[uU]\+[0-9a-fA-F]{2,6}$/.test(s)) return parseInt(s.slice(2), 16);
        if (/^0[xX][0-9a-fA-F]{2,6}$/.test(s)) return parseInt(s.slice(2), 16);
        return s.codePointAt(0);
    }

    function findGidForCode(subfont, code) {
        if (code === null || code === undefined) return 0;
        const cmapTbl = subfont.tables["cmap"];
        const maxpTbl = subfont.tables["maxp"];
        if (!cmapTbl || !maxpTbl) return 0;
        const numGlyphs = new DataView(maxpTbl.bytes.buffer, maxpTbl.bytes.byteOffset, maxpTbl.bytes.byteLength).getUint16(4, false);
        const cv = new DataView(cmapTbl.bytes.buffer, cmapTbl.bytes.byteOffset, cmapTbl.bytes.byteLength);
        const numSubtables = cv.getUint16(2, false);

        // Prefer format 12 (full Unicode), then format 4 (BMP)
        let format4Gid = 0;
        for (let s = 0; s < numSubtables; s++) {
            const subOff = cv.getUint32(4 + s * 8 + 4, false);
            if (subOff + 4 > cmapTbl.bytes.byteLength) continue;
            const format = cv.getUint16(subOff, false);
            if (format === 12) {
                const nGroups = cv.getUint32(subOff + 12, false);
                let lo = 0, hi = nGroups - 1;
                while (lo <= hi) {
                    const mid = (lo + hi) >> 1;
                    const gp = subOff + 16 + mid * 12;
                    const sChar = cv.getUint32(gp, false);
                    const eChar = cv.getUint32(gp + 4, false);
                    if (code < sChar) hi = mid - 1;
                    else if (code > eChar) lo = mid + 1;
                    else {
                        const gid = cv.getUint32(gp + 8, false) + (code - sChar);
                        if (gid > 0 && gid < numGlyphs) return gid;
                        break;
                    }
                }
            } else if (format === 4 && code <= 0xFFFF && format4Gid === 0) {
                const segCount = cv.getUint16(subOff + 6, false) >> 1;
                const endOff = subOff + 14;
                const startOff = endOff + segCount * 2 + 2;
                const deltaOff = startOff + segCount * 2;
                const rangeOff = deltaOff + segCount * 2;
                for (let i = 0; i < segCount; i++) {
                    const endCode = cv.getUint16(endOff + i * 2, false);
                    if (code > endCode) continue;
                    const startCode = cv.getUint16(startOff + i * 2, false);
                    if (code < startCode) break;
                    const idDelta = cv.getInt16(deltaOff + i * 2, false);
                    const idRangeOffset = cv.getUint16(rangeOff + i * 2, false);
                    let gid = 0;
                    if (idRangeOffset === 0) {
                        gid = (code + idDelta) & 0xFFFF;
                    } else {
                        const p = rangeOff + i * 2 + idRangeOffset + (code - startCode) * 2;
                        if (p + 2 <= cmapTbl.bytes.byteLength) {
                            gid = cv.getUint16(p, false);
                            if (gid !== 0) gid = (gid + idDelta) & 0xFFFF;
                        }
                    }
                    if (gid > 0 && gid < numGlyphs) format4Gid = gid;
                    break;
                }
            }
        }
        return format4Gid;
    }

    function getGlyphRange(locaView, isLongLoca, gid, glyfLen) {
        let gStart, gEnd;
        if (isLongLoca) {
            gStart = locaView.getUint32(gid * 4, false);
            gEnd = locaView.getUint32((gid + 1) * 4, false);
        } else {
            gStart = locaView.getUint16(gid * 2, false) * 2;
            gEnd = locaView.getUint16((gid + 1) * 2, false) * 2;
        }
        if (gEnd > glyfLen) gEnd = glyfLen;
        return [gStart, gEnd];
    }

    // ------------------------------------------------------------------------
    // TrueType Simple & Composite Glyph Decoder / Decomposer / Encoder
    // ------------------------------------------------------------------------
    function decodeSimpleGlyph(glyfBytes, gStart, numContours) {
        const view = new DataView(glyfBytes.buffer, glyfBytes.byteOffset, glyfBytes.byteLength);
        let pos = gStart + 10;

        const endPts = new Uint16Array(numContours);
        for (let c = 0; c < numContours; c++) {
            endPts[c] = view.getUint16(pos, false);
            pos += 2;
        }
        const numPoints = numContours > 0 ? endPts[numContours - 1] + 1 : 0;

        const insLen = view.getUint16(pos, false);
        pos += 2 + insLen;

        const flags = new Uint8Array(numPoints);
        let p = 0;
        while (p < numPoints) {
            const flag = glyfBytes[pos++];
            flags[p++] = flag;
            if (flag & 0x08) {
                const repeat = glyfBytes[pos++];
                for (let r = 0; r < repeat && p < numPoints; r++) {
                    flags[p++] = flag;
                }
            }
        }

        const xs = new Int32Array(numPoints);
        let x = 0;
        for (let i = 0; i < numPoints; i++) {
            const f = flags[i];
            if (f & 0x02) {
                const dx = glyfBytes[pos++];
                x += (f & 0x10) ? dx : -dx;
            } else if (!(f & 0x10)) {
                x += view.getInt16(pos, false);
                pos += 2;
            }
            xs[i] = x;
        }

        const ys = new Int32Array(numPoints);
        let y = 0;
        for (let i = 0; i < numPoints; i++) {
            const f = flags[i];
            if (f & 0x04) {
                const dy = glyfBytes[pos++];
                y += (f & 0x20) ? dy : -dy;
            } else if (!(f & 0x20)) {
                y += view.getInt16(pos, false);
                pos += 2;
            }
            ys[i] = y;
        }

        const onCurve = new Uint8Array(numPoints);
        for (let i = 0; i < numPoints; i++) {
            onCurve[i] = flags[i] & 0x01;
        }

        return { endPts, onCurve, xs, ys };
    }

    // Flatten composite glyph into simple contours (matches decompose_glyph in glyph_modifier.py)
    function decodeOrDecomposeGlyph(glyfBytes, locaView, isLongLoca, gid, depth = 0) {
        if (depth > 8) return { endPts: [], onCurve: [], xs: [], ys: [] };
        const [gStart, gEnd] = getGlyphRange(locaView, isLongLoca, gid, glyfBytes.byteLength);
        if (gEnd <= gStart) return { endPts: [], onCurve: [], xs: [], ys: [] };

        const view = new DataView(glyfBytes.buffer, glyfBytes.byteOffset, glyfBytes.byteLength);
        const numContours = view.getInt16(gStart, false);
        if (numContours > 0) {
            const d = decodeSimpleGlyph(glyfBytes, gStart, numContours);
            return {
                endPts: Array.from(d.endPts),
                onCurve: Array.from(d.onCurve),
                xs: Array.from(d.xs),
                ys: Array.from(d.ys)
            };
        }
        if (numContours === 0) return { endPts: [], onCurve: [], xs: [], ys: [] };

        // Composite: recursively flatten components
        const allEndPts = [], allOnCurve = [], allXs = [], allYs = [];
        let pos = gStart + 10;
        while (pos + 4 <= gEnd) {
            const flags = view.getUint16(pos, false);
            const compGid = view.getUint16(pos + 2, false);
            pos += 4;
            const isWords = (flags & 0x0001) !== 0;
            const isXY = (flags & 0x0002) !== 0;
            let dx = 0, dy = 0;
            if (isWords) {
                if (isXY) { dx = view.getInt16(pos, false); dy = view.getInt16(pos + 2, false); }
                pos += 4;
            } else {
                if (isXY) { dx = view.getInt8(pos); dy = view.getInt8(pos + 1); }
                pos += 2;
            }
            let xx = 1, xy = 0, yx = 0, yy = 1;
            if (flags & 0x0008) {
                xx = yy = view.getInt16(pos, false) / 16384.0;
                pos += 2;
            } else if (flags & 0x0040) {
                xx = view.getInt16(pos, false) / 16384.0;
                yy = view.getInt16(pos + 2, false) / 16384.0;
                pos += 4;
            } else if (flags & 0x0080) {
                xx = view.getInt16(pos, false) / 16384.0;
                xy = view.getInt16(pos + 2, false) / 16384.0;
                yx = view.getInt16(pos + 4, false) / 16384.0;
                yy = view.getInt16(pos + 6, false) / 16384.0;
                pos += 8;
            }

            const sub = decodeOrDecomposeGlyph(glyfBytes, locaView, isLongLoca, compGid, depth + 1);
            const basePt = allXs.length;
            for (let i = 0; i < sub.xs.length; i++) {
                const sx = sub.xs[i], sy = sub.ys[i];
                allXs.push(Math.round(sx * xx + sy * yx + dx));
                allYs.push(Math.round(sx * xy + sy * yy + dy));
                allOnCurve.push(sub.onCurve[i]);
            }
            for (let c = 0; c < sub.endPts.length; c++) {
                allEndPts.push(basePt + sub.endPts[c]);
            }
            if (!(flags & 0x0020)) break;
        }
        return { endPts: allEndPts, onCurve: allOnCurve, xs: allXs, ys: allYs };
    }

    function encodeSimpleGlyph(endPts, onCurve, xs, ys) {
        const numContours = endPts.length;
        const n = xs.length;
        if (numContours === 0 || n === 0) {
            return { bytes: new Uint8Array(0), xMin: 0, yMin: 0, xMax: 0, yMax: 0 };
        }

        let xMin = xs[0], xMax = xs[0], yMin = ys[0], yMax = ys[0];
        for (let i = 1; i < n; i++) {
            const vx = xs[i], vy = ys[i];
            if (vx < xMin) xMin = vx;
            if (vx > xMax) xMax = vx;
            if (vy < yMin) yMin = vy;
            if (vy > yMax) yMax = vy;
        }

        xMin = Math.max(-32768, Math.min(32767, xMin));
        yMin = Math.max(-32768, Math.min(32767, yMin));
        xMax = Math.max(-32768, Math.min(32767, xMax));
        yMax = Math.max(-32768, Math.min(32767, yMax));

        const rawFlags = new Uint8Array(n);
        let xBufLen = 0, yBufLen = 0;
        let prevX = 0, prevY = 0;

        for (let i = 0; i < n; i++) {
            const dx = xs[i] - prevX;
            const dy = ys[i] - prevY;
            prevX = xs[i];
            prevY = ys[i];

            let flag = onCurve[i] ? 0x01 : 0x00;

            if (dx === 0) {
                flag |= 0x10;
            } else if (dx >= -255 && dx <= 255) {
                flag |= 0x02 | (dx > 0 ? 0x10 : 0x00);
                xBufLen += 1;
            } else {
                xBufLen += 2;
            }

            if (dy === 0) {
                flag |= 0x20;
            } else if (dy >= -255 && dy <= 255) {
                flag |= 0x04 | (dy > 0 ? 0x20 : 0x00);
                yBufLen += 1;
            } else {
                yBufLen += 2;
            }
            rawFlags[i] = flag;
        }

        const compFlags = [];
        for (let i = 0; i < n; ) {
            const f = rawFlags[i];
            let run = 1;
            while (i + run < n && rawFlags[i + run] === f && run < 256) run++;
            if (run > 2) {
                compFlags.push(f | 0x08, run - 1);
            } else {
                for (let k = 0; k < run; k++) compFlags.push(f);
            }
            i += run;
        }

        const unpaddedLen = 10 + numContours * 2 + 2 + compFlags.length + xBufLen + yBufLen;
        const paddedLen = (unpaddedLen + 3) & ~3;
        const out = new Uint8Array(paddedLen);
        const view = new DataView(out.buffer);

        view.setInt16(0, numContours, false);
        view.setInt16(2, xMin, false);
        view.setInt16(4, yMin, false);
        view.setInt16(6, xMax, false);
        view.setInt16(8, yMax, false);

        let pos = 10;
        for (let c = 0; c < numContours; c++) {
            view.setUint16(pos, endPts[c], false);
            pos += 2;
        }
        view.setUint16(pos, 0, false);
        pos += 2;

        for (let i = 0; i < compFlags.length; i++) out[pos++] = compFlags[i];

        prevX = 0;
        for (let i = 0; i < n; i++) {
            const dx = xs[i] - prevX;
            prevX = xs[i];
            if (dx === 0) continue;
            if (dx >= -255 && dx <= 255) out[pos++] = Math.abs(dx);
            else { view.setInt16(pos, dx, false); pos += 2; }
        }

        prevY = 0;
        for (let i = 0; i < n; i++) {
            const dy = ys[i] - prevY;
            prevY = ys[i];
            if (dy === 0) continue;
            if (dy >= -255 && dy <= 255) out[pos++] = Math.abs(dy);
            else { view.setInt16(pos, dy, false); pos += 2; }
        }

        return { bytes: out, xMin, yMin, xMax, yMax };
    }

    function scaleCompositeGlyph(glyfBytes, gStart, gEnd, factor) {
        const view = new DataView(glyfBytes.buffer, glyfBytes.byteOffset, glyfBytes.byteLength);
        const origXMin = view.getInt16(gStart + 2, false);
        const origYMin = view.getInt16(gStart + 4, false);
        const origXMax = view.getInt16(gStart + 6, false);
        const origYMax = view.getInt16(gStart + 8, false);

        const components = [];
        let pos = gStart + 10;
        while (pos + 4 <= gEnd) {
            let flags = view.getUint16(pos, false);
            const glyphIndex = view.getUint16(pos + 2, false);
            pos += 4;
            const isWords = (flags & 0x0001) !== 0;
            const isXY = (flags & 0x0002) !== 0;
            let arg1, arg2;
            if (isWords) {
                arg1 = isXY ? view.getInt16(pos, false) : view.getUint16(pos, false);
                arg2 = isXY ? view.getInt16(pos + 2, false) : view.getUint16(pos + 2, false);
                pos += 4;
            } else {
                arg1 = isXY ? view.getInt8(pos) : view.getUint8(pos);
                arg2 = isXY ? view.getInt8(pos + 1) : view.getUint8(pos + 1);
                pos += 2;
            }
            let scaleBytes = null;
            if (flags & 0x0008) { scaleBytes = glyfBytes.slice(pos, pos + 2); pos += 2; }
            else if (flags & 0x0040) { scaleBytes = glyfBytes.slice(pos, pos + 4); pos += 4; }
            else if (flags & 0x0080) { scaleBytes = glyfBytes.slice(pos, pos + 8); pos += 8; }

            const more = (flags & 0x0020) !== 0;
            flags = flags & ~0x0100;
            if (isXY) {
                arg1 = Math.round(arg1 * factor);
                arg2 = Math.round(arg2 * factor);
                if (arg1 < -128 || arg1 > 127 || arg2 < -128 || arg2 > 127) flags |= 0x0001;
                else flags &= ~0x0001;
            }
            components.push({ flags, glyphIndex, arg1, arg2, scaleBytes, isXY });
            if (!more) break;
        }

        let bodyLen = 10;
        for (const c of components) {
            bodyLen += 4 + ((c.flags & 0x0001) ? 4 : 2) + (c.scaleBytes ? c.scaleBytes.byteLength : 0);
        }
        const paddedLen = (bodyLen + 3) & ~3;
        const out = new Uint8Array(paddedLen);
        const ov = new DataView(out.buffer);
        const xMin = Math.round(origXMin * factor), yMin = Math.round(origYMin * factor);
        const xMax = Math.round(origXMax * factor), yMax = Math.round(origYMax * factor);
        ov.setInt16(0, -1, false);
        ov.setInt16(2, xMin, false);
        ov.setInt16(4, yMin, false);
        ov.setInt16(6, xMax, false);
        ov.setInt16(8, yMax, false);

        let w = 10;
        for (const c of components) {
            ov.setUint16(w, c.flags, false);
            ov.setUint16(w + 2, c.glyphIndex, false);
            w += 4;
            if (c.flags & 0x0001) {
                if (c.isXY) { ov.setInt16(w, c.arg1, false); ov.setInt16(w + 2, c.arg2, false); }
                else { ov.setUint16(w, c.arg1, false); ov.setUint16(w + 2, c.arg2, false); }
                w += 4;
            } else {
                if (c.isXY) { ov.setInt8(w, c.arg1); ov.setInt8(w + 1, c.arg2); }
                else { ov.setUint8(w, c.arg1); ov.setUint8(w + 1, c.arg2); }
                w += 2;
            }
            if (c.scaleBytes) { out.set(c.scaleBytes, w); w += c.scaleBytes.byteLength; }
        }
        return { bytes: out, xMin, yMin, xMax, yMax };
    }

    // ------------------------------------------------------------------------
    // TrueType Quadratic Bézier Corner Rounding (字体圆润化 / 尖角变圆体)
    // ------------------------------------------------------------------------
    function roundSimpleGlyphCorners(endPts, onCurve, xs, ys, roundnessPct, upm) {
        if (!roundnessPct || roundnessPct <= 0) {
            return { endPts, onCurve, xs, ys };
        }
        const t = Math.min(1.0, Math.max(0.0, roundnessPct / 100.0));
        // Max fillet radius up to 7.8% of UPM (rounds full ~150-unit stroke ends cleanly into semicircles)
        const radius = t * ((upm || 1000) * 0.078);
        if (radius < 1.5) return { endPts, onCurve, xs, ys };

        const outXs = [];
        const outYs = [];
        const outOn = [];
        const outEndPts = [];
        let start = 0;

        for (let c = 0; c < endPts.length; c++) {
            const end = endPts[c];
            const N = end - start + 1;
            if (N < 3) {
                for (let k = start; k <= end; k++) {
                    outXs.push(xs[k]); outYs.push(ys[k]); outOn.push(onCurve[k]);
                }
                if (outXs.length > 0) outEndPts.push(outXs.length - 1);
                start = end + 1;
                continue;
            }

            // Pass 1: Collapse near-duplicate points within 1 unit to prevent blocked fillets
            const cXs = [], cYs = [], cOn = [];
            for (let i = 0; i < N; i++) {
                const idx = start + i;
                if (cXs.length > 0 && Math.abs(xs[idx] - cXs[cXs.length - 1]) <= 1 && Math.abs(ys[idx] - cYs[cYs.length - 1]) <= 1) {
                    if (onCurve[idx] === 1) cOn[cOn.length - 1] = 1;
                    continue;
                }
                cXs.push(xs[idx]); cYs.push(ys[idx]); cOn.push(onCurve[idx]);
            }
            const M = cXs.length;
            if (M < 3) {
                for (let k = 0; k < M; k++) {
                    outXs.push(cXs[k]); outYs.push(cYs[k]); outOn.push(cOn[k]);
                }
                if (outXs.length > 0) outEndPts.push(outXs.length - 1);
                start = end + 1;
                continue;
            }

            // Pass 2: True Quadratic Bézier Fillet at every sharp on-curve corner
            for (let i = 0; i < M; i++) {
                const prev = (i - 1 + M) % M;
                const next = (i + 1) % M;

                if (cOn[i] === 1) {
                    const dx1 = cXs[i] - cXs[prev];
                    const dy1 = cYs[i] - cYs[prev];
                    const L1 = Math.hypot(dx1, dy1);
                    const dx2 = cXs[next] - cXs[i];
                    const dy2 = cYs[next] - cYs[i];
                    const L2 = Math.hypot(dx2, dy2);

                    if (L1 >= 3 && L2 >= 3) {
                        const ux1 = dx1 / L1, uy1 = dy1 / L1;
                        const ux2 = dx2 / L2, uy2 = dy2 / L2;
                        const dot = ux1 * ux2 + uy1 * uy2;
                        if (dot < 0.90) {
                            const maxD1 = L1 * (cOn[prev] === 1 ? 0.48 : 0.36);
                            const maxD2 = L2 * (cOn[next] === 1 ? 0.48 : 0.36);
                            const d = Math.min(radius, maxD1, maxD2);
                            if (d >= 1.5) {
                                const ex = Math.round(cXs[i] - ux1 * d);
                                const ey = Math.round(cYs[i] - uy1 * d);
                                const ox = Math.round(cXs[i] + ux2 * d);
                                const oy = Math.round(cYs[i] + uy2 * d);
                                outXs.push(ex, cXs[i], ox);
                                outYs.push(ey, cYs[i], oy);
                                outOn.push(1, 0, 1);
                                continue;
                            }
                        }
                    }
                }

                outXs.push(cXs[i]);
                outYs.push(cYs[i]);
                outOn.push(cOn[i]);
            }
            outEndPts.push(outXs.length - 1);
            start = end + 1;
        }

        return {
            endPts: Uint16Array.from(outEndPts),
            onCurve: Uint8Array.from(outOn),
            xs: Int32Array.from(outXs),
            ys: Int32Array.from(outYs)
        };
    }

    // ------------------------------------------------------------------------
    // Normal-vector Dilation + Scaling (digit_modifier.py parity + safe norm)
    // ------------------------------------------------------------------------
    function transformCoordsDigit(endPts, xs, ys, sizeFactor, weightDelta) {
        const n = xs.length;
        const newXs = new Int32Array(n);
        const newYs = new Int32Array(n);
        let start = 0;
        for (let c = 0; c < endPts.length; c++) {
            const end = endPts[c];
            const N = end - start + 1;
            for (let i = 0; i < N; i++) {
                const prevIdx = start + ((i - 1 + N) % N);
                const currIdx = start + i;
                const nextIdx = start + ((i + 1) % N);
                const dx = xs[nextIdx] - xs[prevIdx];
                const dy = ys[nextIdx] - ys[prevIdx];
                const dist = Math.hypot(dx, dy);
                let nx = 0.0, ny = 0.0;
                if (dist >= 1e-5 && weightDelta !== 0.0) {
                    nx = -dy / dist;
                    ny = dx / dist;
                }
                newXs[currIdx] = Math.round((xs[currIdx] + nx * weightDelta) * sizeFactor);
                newYs[currIdx] = Math.round((ys[currIdx] + ny * (weightDelta * 0.75)) * sizeFactor);
            }
            start = end + 1;
        }
        return { xs: newXs, ys: newYs };
    }

    // ------------------------------------------------------------------------
    // Image-to-Glyph: Dual-Grid Contour Tracing + RDP (glyph_modifier.py parity)
    // ------------------------------------------------------------------------
    function traceBinaryMaskContours(mask, H, W) {
        const padW = W + 2;
        const padded = new Uint8Array((H + 2) * padW);
        for (let r = 0; r < H; r++) {
            for (let c = 0; c < W; c++) {
                padded[(r + 1) * padW + (c + 1)] = mask[r * W + c] ? 1 : 0;
            }
        }

        const edges = new Map();
        const addEdge = (r1, c1, r2, c2) => {
            const k1 = (r1 << 16) | c1;
            const k2 = (r2 << 16) | c2;
            let list = edges.get(k1);
            if (!list) { list = []; edges.set(k1, list); }
            list.push(k2);
        };

        for (let r = 0; r <= H; r++) {
            for (let c = 0; c < W; c++) {
                const top = padded[r * padW + (c + 1)];
                const bottom = padded[(r + 1) * padW + (c + 1)];
                if (top !== bottom) {
                    if (top === 0 && bottom === 1) addEdge(r, c, r, c + 1);
                    else addEdge(r, c + 1, r, c);
                }
            }
        }
        for (let r = 0; r < H; r++) {
            for (let c = 0; c <= W; c++) {
                const left = padded[(r + 1) * padW + c];
                const right = padded[(r + 1) * padW + (c + 1)];
                if (left !== right) {
                    if (left === 1 && right === 0) addEdge(r, c, r + 1, c);
                    else addEdge(r + 1, c, r, c);
                }
            }
        }

        const visited = new Set();
        const loops = [];
        for (const [start, nxtList] of edges.entries()) {
            for (const nxt of nxtList) {
                const ek = start + "_" + nxt;
                if (visited.has(ek)) continue;
                const loop = [[start >> 16, start & 0xFFFF]];
                let curr = nxt;
                visited.add(ek);
                let steps = 0;
                while (curr !== start && steps < 20000) {
                    loop.push([curr >> 16, curr & 0xFFFF]);
                    const cands = edges.get(curr) || [];
                    let chosen = -1;
                    for (const cand of cands) {
                        if (!visited.has(curr + "_" + cand)) { chosen = cand; break; }
                    }
                    if (chosen < 0) break;
                    visited.add(curr + "_" + chosen);
                    curr = chosen;
                    steps++;
                }
                if (loop.length >= 4 && curr === start) loops.push(loop);
            }
        }
        return loops;
    }

    function rdpSimplify(points, epsilon = 1.2) {
        if (points.length <= 3) return points;
        function _rdp(arr, start, end, eps) {
            if (end - start <= 1) return [arr[start], arr[end]];
            const p1 = arr[start], p2 = arr[end];
            const vx = p2[0] - p1[0], vy = p2[1] - p1[1];
            const vlen = Math.hypot(vx, vy);
            let maxDist = -1, maxIdx = start;
            for (let i = start + 1; i < end; i++) {
                let d;
                if (vlen < 1e-6) {
                    d = Math.hypot(arr[i][0] - p1[0], arr[i][1] - p1[1]);
                } else {
                    const wx = arr[i][0] - p1[0], wy = arr[i][1] - p1[1];
                    const proj = (wx * vx + wy * vy) / vlen;
                    const px = (vx / vlen) * proj, py = (vy / vlen) * proj;
                    d = Math.hypot(wx - px, wy - py);
                }
                if (d > maxDist) { maxDist = d; maxIdx = i; }
            }
            if (maxDist > eps) {
                const left = _rdp(arr, start, maxIdx, eps);
                const right = _rdp(arr, maxIdx, end, eps);
                return left.slice(0, -1).concat(right);
            }
            return [arr[start], arr[end]];
        }
        return _rdp(points, 0, points.length - 1, epsilon);
    }

    function buildGlyphFromBinaryMask(mask, W, H, upm, targetAw, paddingPct = 0.08, simplifyEps = 1.2) {
        const rawLoops = traceBinaryMaskContours(mask, H, W);
        if (!rawLoops.length) throw new Error("未能从图像中追踪到有效的闭合轮廓，请调整二值化阈值或反相开关。");
        const loops = [];
        for (const loop of rawLoops) {
            const simp = rdpSimplify(loop, simplifyEps);
            if (simp.length >= 3) loops.push(simp);
        }
        if (!loops.length) throw new Error("轮廓简化后有效点数过少，请调低平滑强度。");

        const padH = Math.round(upm * paddingPct);
        const contentH = upm - padH * 2;
        const aspect = W / Math.max(1, H);
        const glyphContentW = Math.round(contentH * aspect);
        const aw = targetAw || Math.max(upm, glyphContentW + padH * 2);
        const lsb = Math.max(20, Math.floor((aw - glyphContentW) / 2));

        const allXs = [], allYs = [], allOnCurve = [], endPts = [];
        for (const loop of loops) {
            for (const [r, c] of loop) {
                const x = Math.round(lsb + (c / Math.max(1, W)) * glyphContentW);
                const y = Math.round(padH + ((H - r) / Math.max(1, H)) * contentH);
                allXs.push(x);
                allYs.push(y);
                allOnCurve.push(1);
            }
            endPts.push(allXs.length - 1);
        }
        const encoded = encodeSimpleGlyph(endPts, allOnCurve, allXs, allYs);
        return {
            encoded,
            aw,
            lsb,
            contourCount: endPts.length,
            pointCount: allXs.length
        };
    }

    // ------------------------------------------------------------------------
    // Rebuild glyf & 32-bit loca table (supports batch transform OR custom glyph replacement)
    // ------------------------------------------------------------------------
    function rebuildGlyfAndLoca(subfont, options) {
        const glyfTbl = subfont.tables["glyf"];
        const locaTbl = subfont.tables["loca"];
        const headTbl = subfont.tables["head"];
        const maxpTbl = subfont.tables["maxp"];
        if (!glyfTbl || !locaTbl || !headTbl || !maxpTbl) {
            throw new Error("该字体缺少 TrueType 必需的 glyf/loca/head/maxp 表（暂不支持 CFF/OTF 轮廓）。");
        }

        const headView = new DataView(headTbl.bytes.buffer, headTbl.bytes.byteOffset, headTbl.bytes.byteLength);
        const maxpView = new DataView(maxpTbl.bytes.buffer, maxpTbl.bytes.byteOffset, maxpTbl.bytes.byteLength);
        const locaView = new DataView(locaTbl.bytes.buffer, locaTbl.bytes.byteOffset, locaTbl.bytes.byteLength);
        const glyfView = new DataView(glyfTbl.bytes.buffer, glyfTbl.bytes.byteOffset, glyfTbl.bytes.byteLength);

        const numGlyphs = maxpView.getUint16(4, false);
        const upm = headView.getUint16(18, false) || 1000;
        const isLongLoca = headView.getInt16(50, false) === 1;

        const targetGids = options.targetGids || null;
        const sizeFactor = options.sizeFactor !== undefined ? options.sizeFactor : 1.0;
        const weightDelta = options.weightDelta || 0;
        const yOffset = options.yOffset || 0;
        const roundness = options.roundness || 0;
        const customOverrideMap = options.customOverrideMap || null; // Map<gid, { bytes, xMin, yMin, xMax, yMax }>

        const glyphChunks = new Array(numGlyphs);
        const newLoca = new Uint8Array((numGlyphs + 1) * 4);
        const newLocaView = new DataView(newLoca.buffer);

        let curOffset = 0;
        let globalXMin = 32767, globalYMin = 32767, globalXMax = -32768, globalYMax = -32768;
        let maxPoints = 0, maxContours = 0;
        let hasAnyBBox = false;
        const sampleMetrics = [];

        for (let gid = 0; gid < numGlyphs; gid++) {
            newLocaView.setUint32(gid * 4, curOffset, false);

            if (customOverrideMap && customOverrideMap.has(gid)) {
                const ov = customOverrideMap.get(gid);
                if (ov && ov.bytes && ov.bytes.byteLength > 0) {
                    glyphChunks[gid] = ov.bytes;
                    curOffset += ov.bytes.byteLength;
                    if (ov.xMin < globalXMin) globalXMin = ov.xMin;
                    if (ov.yMin < globalYMin) globalYMin = ov.yMin;
                    if (ov.xMax > globalXMax) globalXMax = ov.xMax;
                    if (ov.yMax > globalYMax) globalYMax = ov.yMax;
                    if (ov.pointCount && ov.pointCount > maxPoints) maxPoints = ov.pointCount;
                    if (ov.contourCount && ov.contourCount > maxContours) maxContours = ov.contourCount;
                    hasAnyBBox = true;
                } else {
                    glyphChunks[gid] = null;
                }
                continue;
            }

            const [gStart, gEnd] = getGlyphRange(locaView, isLongLoca, gid, glyfTbl.bytes.byteLength);
            if (gEnd <= gStart) {
                glyphChunks[gid] = null;
                continue;
            }

            const shouldTransform = (customOverrideMap === null) && ((targetGids === null) || targetGids.has(gid));
            if (!shouldTransform) {
                const rawLen = gEnd - gStart;
                const padded = (rawLen + 3) & ~3;
                const copy = new Uint8Array(padded);
                copy.set(glyfTbl.bytes.subarray(gStart, gEnd), 0);
                glyphChunks[gid] = copy;
                curOffset += padded;

                const oxMin = glyfView.getInt16(gStart + 2, false);
                const oyMin = glyfView.getInt16(gStart + 4, false);
                const oxMax = glyfView.getInt16(gStart + 6, false);
                const oyMax = glyfView.getInt16(gStart + 8, false);
                if (oxMin < globalXMin) globalXMin = oxMin;
                if (oyMin < globalYMin) globalYMin = oyMin;
                if (oxMax > globalXMax) globalXMax = oxMax;
                if (oyMax > globalYMax) globalYMax = oyMax;
                hasAnyBBox = true;
                continue;
            }

            const numContours = glyfView.getInt16(gStart, false);
            const origXMin = glyfView.getInt16(gStart + 2, false);
            const origYMin = glyfView.getInt16(gStart + 4, false);
            const origXMax = glyfView.getInt16(gStart + 6, false);
            const origYMax = glyfView.getInt16(gStart + 8, false);

            const upmScale = (targetGids === null) ? (upm / 1000.0) : 1.0;
            const effWeight = weightDelta * upmScale;
            let res;
            if (numContours > 0) {
                const decoded = decodeSimpleGlyph(glyfTbl.bytes, gStart, numContours);
                let newXs, newYs;
                if (effWeight !== 0) {
                    const t = transformCoordsDigit(decoded.endPts, decoded.xs, decoded.ys, sizeFactor, effWeight);
                    newXs = t.xs; newYs = t.ys;
                } else {
                    newXs = new Int32Array(decoded.xs.length);
                    newYs = new Int32Array(decoded.ys.length);
                    for (let i = 0; i < decoded.xs.length; i++) {
                        newXs[i] = Math.round(decoded.xs[i] * sizeFactor);
                        newYs[i] = Math.round(decoded.ys[i] * sizeFactor);
                    }
                }
                if (yOffset !== 0) {
                    for (let i = 0; i < newYs.length; i++) newYs[i] += yOffset;
                }
                let finalEndPts = decoded.endPts;
                let finalOnCurve = decoded.onCurve;
                if (roundness > 0) {
                    const r = roundSimpleGlyphCorners(finalEndPts, finalOnCurve, newXs, newYs, roundness, upm * sizeFactor);
                    finalEndPts = r.endPts;
                    finalOnCurve = r.onCurve;
                    newXs = r.xs;
                    newYs = r.ys;
                }
                if (newXs.length > maxPoints) maxPoints = newXs.length;
                if (finalEndPts.length > maxContours) maxContours = finalEndPts.length;
                res = encodeSimpleGlyph(finalEndPts, finalOnCurve, newXs, newYs);
            } else if (numContours < 0) {
                res = scaleCompositeGlyph(glyfTbl.bytes, gStart, gEnd, sizeFactor);
                if (yOffset !== 0 && res.bytes.byteLength >= 10) {
                    res.yMin = Math.max(-32768, Math.min(32767, res.yMin + yOffset));
                    res.yMax = Math.max(-32768, Math.min(32767, res.yMax + yOffset));
                    const cv = new DataView(res.bytes.buffer);
                    cv.setInt16(4, res.yMin, false);
                    cv.setInt16(8, res.yMax, false);
                }
            } else {
                glyphChunks[gid] = null;
                continue;
            }

            if (res.bytes.byteLength > 0) {
                glyphChunks[gid] = res.bytes;
                curOffset += res.bytes.byteLength;
                if (res.xMin < globalXMin) globalXMin = res.xMin;
                if (res.yMin < globalYMin) globalYMin = res.yMin;
                if (res.xMax > globalXMax) globalXMax = res.xMax;
                if (res.yMax > globalYMax) globalYMax = res.yMax;
                hasAnyBBox = true;

                if (sampleMetrics.length < 12 && (origXMax - origXMin) > 20 && (origYMax - origYMin) > 20) {
                    sampleMetrics.push({
                        gid,
                        wOrig: origXMax - origXMin,
                        wNew: res.xMax - res.xMin,
                        hOrig: origYMax - origYMin,
                        hNew: res.yMax - res.yMin
                    });
                }
            } else {
                glyphChunks[gid] = null;
            }
        }

        newLocaView.setUint32(numGlyphs * 4, curOffset, false);
        const newGlyf = new Uint8Array(curOffset);
        let writePos = 0;
        for (let gid = 0; gid < numGlyphs; gid++) {
            const chunk = glyphChunks[gid];
            if (chunk) { newGlyf.set(chunk, writePos); writePos += chunk.byteLength; }
        }

        let avgWRatio = sizeFactor, avgHRatio = sizeFactor;
        if (sampleMetrics.length > 0) {
            let sw = 0, sh = 0;
            for (const m of sampleMetrics) { sw += m.wNew / m.wOrig; sh += m.hNew / m.hOrig; }
            avgWRatio = sw / sampleMetrics.length;
            avgHRatio = sh / sampleMetrics.length;
        }

        return {
            glyf: newGlyf,
            loca: newLoca,
            xMin: hasAnyBBox ? globalXMin : 0,
            yMin: hasAnyBBox ? globalYMin : 0,
            xMax: hasAnyBBox ? globalXMax : 0,
            yMax: hasAnyBBox ? globalYMax : 0,
            numGlyphs,
            maxPoints,
            maxContours,
            avgWRatio,
            avgHRatio
        };
    }

    function updateMetricsAndGlobals(subfont, glyfResult, options) {
        const sizeFactor = options.sizeFactor !== undefined ? options.sizeFactor : 1.0;
        const extraSpacing = options.extraSpacing || 0;
        const weightDelta = options.weightDelta || 0;
        const targetGids = options.targetGids || null;
        const customHmtxMap = options.customHmtxMap || null; // Map<gid, [aw, lsb]>
        const clearGlobalHinting = options.clearGlobalHinting !== false;
        const numGlyphs = glyfResult.numGlyphs;

        const outTables = {};
        for (const tag of Object.keys(subfont.tables)) outTables[tag] = subfont.tables[tag].bytes;
        outTables["glyf"] = glyfResult.glyf;
        outTables["loca"] = glyfResult.loca;

        // Update maxp.maxPoints / maxContours if corner rounding or decomposition increased point count
        if (outTables["maxp"] && outTables["maxp"].byteLength >= 10 && (glyfResult.maxPoints > 0 || glyfResult.maxContours > 0)) {
            const newMaxp = new Uint8Array(outTables["maxp"]);
            const mv = new DataView(newMaxp.buffer);
            const oldMaxPts = mv.getUint16(6, false);
            const oldMaxCnt = mv.getUint16(8, false);
            if (glyfResult.maxPoints > oldMaxPts) mv.setUint16(6, Math.min(65535, glyfResult.maxPoints), false);
            if (glyfResult.maxContours > oldMaxCnt) mv.setUint16(8, Math.min(65535, glyfResult.maxContours), false);
            if (newMaxp.byteLength >= 14) {
                const oldCompPts = mv.getUint16(10, false);
                if (glyfResult.maxPoints * 2 > oldCompPts) mv.setUint16(10, Math.min(65535, Math.max(oldCompPts, glyfResult.maxPoints * 2)), false);
            }
            outTables["maxp"] = newMaxp;
        }

        const newHead = new Uint8Array(outTables["head"]);
        const headView = new DataView(newHead.buffer);
        headView.setInt16(36, glyfResult.xMin, false);
        headView.setInt16(38, glyfResult.yMin, false);
        headView.setInt16(40, glyfResult.xMax, false);
        headView.setInt16(42, glyfResult.yMax, false);
        headView.setInt16(50, 1, false);
        outTables["head"] = newHead;

        if (outTables["hmtx"] && outTables["hhea"]) {
            const oldHhea = new DataView(outTables["hhea"].buffer, outTables["hhea"].byteOffset, outTables["hhea"].byteLength);
            const oldNumHMetrics = oldHhea.getUint16(34, false);
            const oldHmtx = new DataView(outTables["hmtx"].buffer, outTables["hmtx"].byteOffset, outTables["hmtx"].byteLength);
            const lastAw = oldNumHMetrics > 0 ? oldHmtx.getUint16((oldNumHMetrics - 1) * 4, false) : 0;

            let needExpand = false;
            const checkExpand = (setOrMap) => {
                if (!setOrMap) return;
                for (const gid of (setOrMap instanceof Map ? setOrMap.keys() : setOrMap)) {
                    if (gid >= oldNumHMetrics) { needExpand = true; break; }
                }
            };
            checkExpand(targetGids);
            checkExpand(customHmtxMap);

            const newNumHMetrics = needExpand ? numGlyphs : oldNumHMetrics;
            const newHmtxBytes = new Uint8Array(newNumHMetrics * 4 + (numGlyphs - newNumHMetrics) * 2);
            const newHmtx = new DataView(newHmtxBytes.buffer);
            const subUpm = headView.getUint16(18, false) || 1000;
            const boldAwInc = weightDelta > 0
                ? Math.round(weightDelta * (targetGids !== null ? 1.5 : 1.2 * (subUpm / 1000.0)))
                : 0;

            let maxAw = 0, minLsb = 32767, awSum = 0, awCount = 0;

            for (let gid = 0; gid < numGlyphs; gid++) {
                let aw, lsb;
                if (gid < oldNumHMetrics) {
                    aw = oldHmtx.getUint16(gid * 4, false);
                    lsb = oldHmtx.getInt16(gid * 4 + 2, false);
                } else {
                    aw = lastAw;
                    const lsbPos = oldNumHMetrics * 4 + (gid - oldNumHMetrics) * 2;
                    lsb = (lsbPos + 2 <= outTables["hmtx"].byteLength) ? oldHmtx.getInt16(lsbPos, false) : 0;
                }

                if (customHmtxMap && customHmtxMap.has(gid)) {
                    const pair = customHmtxMap.get(gid);
                    aw = Math.max(0, Math.min(65535, Math.round(pair[0])));
                    lsb = Math.max(-32768, Math.min(32767, Math.round(pair[1])));
                } else if (customHmtxMap === null && ((targetGids === null) || targetGids.has(gid))) {
                    aw = Math.max(0, Math.min(65535, Math.round(aw * sizeFactor) + boldAwInc + extraSpacing));
                    lsb = Math.max(-32768, Math.min(32767, Math.round(lsb * sizeFactor)));
                }

                if (gid < newNumHMetrics) {
                    newHmtx.setUint16(gid * 4, aw, false);
                    newHmtx.setInt16(gid * 4 + 2, lsb, false);
                } else {
                    newHmtx.setInt16(newNumHMetrics * 4 + (gid - newNumHMetrics) * 2, lsb, false);
                }

                if (aw > maxAw) maxAw = aw;
                if (lsb < minLsb) minLsb = lsb;
                if (aw > 0) { awSum += aw; awCount++; }
            }

            outTables["hmtx"] = newHmtxBytes;
            const newHhea = new Uint8Array(outTables["hhea"]);
            const hheaView = new DataView(newHhea.buffer);
            hheaView.setUint16(10, maxAw, false);
            hheaView.setInt16(12, minLsb === 32767 ? 0 : minLsb, false);
            hheaView.setUint16(34, newNumHMetrics, false);
            outTables["hhea"] = newHhea;

            if (targetGids === null && customHmtxMap === null && outTables["OS/2"]) {
                const newOs2 = new Uint8Array(outTables["OS/2"]);
                const os2View = new DataView(newOs2.buffer);
                if (awCount > 0) os2View.setInt16(2, Math.round(awSum / awCount), false);
                const os2Ver = os2View.getUint16(0, false);
                if (os2Ver >= 2 && newOs2.byteLength >= 90) {
                    const sx = os2View.getInt16(86, false);
                    const sc = os2View.getInt16(88, false);
                    if (sx) os2View.setInt16(86, Math.round(sx * sizeFactor), false);
                    if (sc) os2View.setInt16(88, Math.round(sc * sizeFactor), false);
                }
                outTables["OS/2"] = newOs2;
            }
        }

        if (targetGids === null && customHmtxMap === null && outTables["vmtx"] && outTables["vhea"]) {
            const vheaView = new DataView(outTables["vhea"].buffer, outTables["vhea"].byteOffset, outTables["vhea"].byteLength);
            const numVMetrics = vheaView.getUint16(34, false);
            const newVmtx = new Uint8Array(outTables["vmtx"]);
            const vmtxView = new DataView(newVmtx.buffer);
            for (let i = 0; i < numVMetrics && i * 4 + 4 <= newVmtx.byteLength; i++) {
                vmtxView.setUint16(i * 4, Math.max(0, Math.round(vmtxView.getUint16(i * 4, false) * sizeFactor)), false);
                vmtxView.setInt16(i * 4 + 2, Math.round(vmtxView.getInt16(i * 4 + 2, false) * sizeFactor), false);
            }
            for (let off = numVMetrics * 4; off + 2 <= newVmtx.byteLength; off += 2) {
                vmtxView.setInt16(off, Math.round(vmtxView.getInt16(off, false) * sizeFactor), false);
            }
            outTables["vmtx"] = newVmtx;
        }

        if (clearGlobalHinting) {
            delete outTables["fpgm"];
            delete outTables["prep"];
        }

        return { sfntVersion: subfont.sfntVersion, tables: outTables };
    }

    function assembleSingleTTF(fontObj) {
        const tags = Object.keys(fontObj.tables).sort();
        const numTables = tags.length;
        let entrySelector = 0;
        while ((1 << (entrySelector + 1)) <= numTables) entrySelector++;
        const searchRange = (1 << entrySelector) * 16;
        const rangeShift = numTables * 16 - searchRange;
        let totalSize = 12 + numTables * 16;
        const tableList = [];

        for (const tag of tags) {
            let bytes = fontObj.tables[tag];
            if (tag === "head") {
                bytes = new Uint8Array(bytes);
                new DataView(bytes.buffer).setUint32(8, 0, false);
            }
            const padded = (bytes.byteLength + 3) & ~3;
            const cs = calcChecksum(bytes);
            tableList.push({ tag, bytes, checkSum: cs, offset: totalSize, length: bytes.byteLength, padded });
            totalSize += padded;
        }

        const out = new Uint8Array(totalSize);
        const view = new DataView(out.buffer);
        view.setUint32(0, fontObj.sfntVersion, false);
        view.setUint16(4, numTables, false);
        view.setUint16(6, searchRange, false);
        view.setUint16(8, entrySelector, false);
        view.setUint16(10, rangeShift, false);

        let headOffset = -1;
        for (let i = 0; i < numTables; i++) {
            const t = tableList[i];
            const recPos = 12 + i * 16;
            writeTag(view, recPos, t.tag);
            view.setUint32(recPos + 4, t.checkSum, false);
            view.setUint32(recPos + 8, t.offset, false);
            view.setUint32(recPos + 12, t.length, false);
            out.set(t.bytes, t.offset);
            if (t.tag === "head") headOffset = t.offset;
        }

        if (headOffset >= 0) {
            const adj = (0xB1B0AFBA - calcChecksum(out)) >>> 0;
            view.setUint32(headOffset + 8, adj, false);
        }
        return out;
    }

    function bytesEqual(a, b) {
        if (a === b) return true;
        if (a.byteLength !== b.byteLength) return false;
        for (let i = 0; i < a.byteLength; i++) if (a[i] !== b[i]) return false;
        return true;
    }

    function assembleTTC(fontObjs, shareTables = true) {
        const numFonts = fontObjs.length;
        const fontOffsets = [];
        const sortedTagsPerFont = [];
        let cursor = 12 + numFonts * 4;
        for (let i = 0; i < numFonts; i++) {
            fontOffsets.push(cursor);
            const tags = Object.keys(fontObjs[i].tables).sort();
            sortedTagsPerFont.push(tags);
            cursor += 12 + tags.length * 16;
        }

        const buckets = new Map();
        const uniqueTables = [];
        const fontTableEntries = [];

        for (let i = 0; i < numFonts; i++) {
            const tags = sortedTagsPerFont[i];
            const entries = [];
            for (const tag of tags) {
                let bytes = fontObjs[i].tables[tag];
                if (tag === "head") {
                    bytes = new Uint8Array(bytes);
                    new DataView(bytes.buffer).setUint32(8, 0, false);
                }
                const cs = calcChecksum(bytes);
                let matched = null;
                if (shareTables) {
                    const key = `${tag}_${bytes.byteLength}_${cs}`;
                    const bucket = buckets.get(key);
                    if (bucket) {
                        for (const cand of bucket) {
                            if (bytesEqual(cand.bytes, bytes)) { matched = cand; break; }
                        }
                    }
                    if (!matched) {
                        const padded = (bytes.byteLength + 3) & ~3;
                        matched = { tag, bytes, checkSum: cs, offset: cursor, length: bytes.byteLength, padded };
                        cursor += padded;
                        uniqueTables.push(matched);
                        if (bucket) bucket.push(matched);
                        else buckets.set(key, [matched]);
                    }
                } else {
                    const padded = (bytes.byteLength + 3) & ~3;
                    matched = { tag, bytes, checkSum: cs, offset: cursor, length: bytes.byteLength, padded };
                    cursor += padded;
                    uniqueTables.push(matched);
                }
                entries.push(matched);
            }
            fontTableEntries.push(entries);
        }

        const out = new Uint8Array(cursor);
        const view = new DataView(out.buffer);
        writeTag(view, 0, "ttcf");
        view.setUint16(4, 1, false);
        view.setUint16(6, 0, false);
        view.setUint32(8, numFonts, false);
        for (let i = 0; i < numFonts; i++) view.setUint32(12 + i * 4, fontOffsets[i], false);

        for (let i = 0; i < numFonts; i++) {
            const off = fontOffsets[i];
            const entries = fontTableEntries[i];
            const numTables = entries.length;
            let entrySelector = 0;
            while ((1 << (entrySelector + 1)) <= numTables) entrySelector++;
            const searchRange = (1 << entrySelector) * 16;
            const rangeShift = numTables * 16 - searchRange;

            view.setUint32(off, fontObjs[i].sfntVersion, false);
            view.setUint16(off + 4, numTables, false);
            view.setUint16(off + 6, searchRange, false);
            view.setUint16(off + 8, entrySelector, false);
            view.setUint16(off + 10, rangeShift, false);

            for (let j = 0; j < numTables; j++) {
                const e = entries[j];
                const rec = off + 12 + j * 16;
                writeTag(view, rec, e.tag);
                view.setUint32(rec + 4, e.checkSum, false);
                view.setUint32(rec + 8, e.offset, false);
                view.setUint32(rec + 12, e.length, false);
            }
        }
        for (const t of uniqueTables) out.set(t.bytes, t.offset);
        return out;
    }

    function findDigitGidsForSubfont(subfont) {
        const digitGids = new Set();
        const maxpTbl = subfont.tables["maxp"];
        const numGlyphs = maxpTbl ? new DataView(maxpTbl.bytes.buffer, maxpTbl.bytes.byteOffset, maxpTbl.bytes.byteLength).getUint16(4, false) : 0;
        const targetChars = [
            0x30,0x31,0x32,0x33,0x34,0x35,0x36,0x37,0x38,0x39,
            0xFF10,0xFF11,0xFF12,0xFF13,0xFF14,0xFF15,0xFF16,0xFF17,0xFF18,0xFF19
        ];
        for (const c of targetChars) {
            const gid = findGidForCode(subfont, c);
            if (gid > 0 && gid < numGlyphs) digitGids.add(gid);
        }

        const postTbl = subfont.tables["post"];
        if (postTbl && postTbl.bytes.byteLength >= 34) {
            const pv = new DataView(postTbl.bytes.buffer, postTbl.bytes.byteOffset, postTbl.bytes.byteLength);
            if (pv.getUint32(0, false) === 0x00020000) {
                const numG = pv.getUint16(32, false);
                let pos = 34 + numG * 2;
                const pascals = [];
                while (pos < postTbl.bytes.byteLength) {
                    const len = postTbl.bytes[pos++];
                    let str = "";
                    for (let k = 0; k < len && pos < postTbl.bytes.byteLength; k++) str += String.fromCharCode(postTbl.bytes[pos++]);
                    pascals.push(str);
                }
                const stdNames = [
                    ".notdef",".null","nonmarkingreturn","space","exclam","quotedbl","numbersign",
                    "dollar","percent","ampersand","quotesingle","parenleft","parenright","asterisk",
                    "plus","comma","hyphen","period","slash","zero","one","two","three","four","five",
                    "six","seven","eight","nine"
                ];
                const digitBases = ["zero","one","two","three","four","five","six","seven","eight","nine"];
                for (let g = 0; g < numG; g++) {
                    const idx = pv.getUint16(34 + g * 2, false);
                    let gname = idx < stdNames.length ? stdNames[idx] : (idx >= 258 && (idx - 258) < pascals.length ? pascals[idx - 258] : "");
                    if (!gname) continue;
                    for (const base of digitBases) {
                        if (gname === base || gname.startsWith(base + ".") || gname.startsWith(base + "_") || gname.startsWith(base + "small") || gname.endsWith("." + base)) {
                            digitGids.add(g);
                            break;
                        }
                    }
                }
            }
        }
        return digitGids;
    }

    function readHmtxForGid(subfont, gid) {
        const hmtxTbl = subfont.tables["hmtx"];
        const hheaTbl = subfont.tables["hhea"];
        if (!hmtxTbl || !hheaTbl) return [1000, 0];
        const numH = new DataView(hheaTbl.bytes.buffer, hheaTbl.bytes.byteOffset, hheaTbl.bytes.byteLength).getUint16(34, false);
        const hv = new DataView(hmtxTbl.bytes.buffer, hmtxTbl.bytes.byteOffset, hmtxTbl.bytes.byteLength);
        if (gid < numH) return [hv.getUint16(gid * 4, false), hv.getInt16(gid * 4 + 2, false)];
        const aw = numH > 0 ? hv.getUint16((numH - 1) * 4, false) : 0;
        const lsbOff = numH * 4 + (gid - numH) * 2;
        const lsb = lsbOff + 2 <= hmtxTbl.bytes.byteLength ? hv.getInt16(lsbOff, false) : 0;
        return [aw, lsb];
    }

    // ------------------------------------------------------------------------
    // Public API 1: Whole-Font True Physical Scaling
    // ------------------------------------------------------------------------
    function scaleFont(arrayBuffer, factor, extraSpacing = 0, weightDelta = 0, yOffset = 0, roundness = 0) {
        const container = parseFontContainer(arrayBuffer);
        const glyfCache = new Map();
        const rebuiltSubfonts = [];
        let firstStats = null;

        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            if (!sf.tables["glyf"] || !sf.tables["loca"]) throw new Error("该字体未包含 TrueType glyf 轮廓表（暂不支持 CFF/OTF 轮廓缩放）。");
            const cacheKey = `${sf.tables["glyf"].offset}_${sf.tables["loca"].offset}`;
            let glyfRes = glyfCache.get(cacheKey);
            if (!glyfRes) {
                glyfRes = rebuildGlyfAndLoca(sf, { targetGids: null, sizeFactor: factor, weightDelta, yOffset, roundness });
                glyfCache.set(cacheKey, glyfRes);
            }
            if (!firstStats) firstStats = glyfRes;
            rebuiltSubfonts.push(updateMetricsAndGlobals(sf, glyfRes, {
                targetGids: null, sizeFactor: factor, extraSpacing, weightDelta, clearGlobalHinting: true
            }));
        }

        const outBytes = container.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return {
            bytes: outBytes, isTTC: container.isTTC, subfontCount: rebuiltSubfonts.length,
            uniqueGlyfCount: glyfCache.size, avgWRatio: firstStats.avgWRatio,
            avgHRatio: firstStats.avgHRatio, numGlyphs: firstStats.numGlyphs
        };
    }

    // ------------------------------------------------------------------------
    // Public API 2: Digit Depth Modification (Size + Weight + Spacing + Roundness)
    // ------------------------------------------------------------------------
    function modifyDigits(arrayBuffer, sizeFactor, weightDelta = 0, spacingDelta = 0, roundness = 0) {
        const container = parseFontContainer(arrayBuffer);
        const glyfCache = new Map();
        const rebuiltSubfonts = [];
        let firstDigitCount = 0, firstStats = null;

        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            if (!sf.tables["glyf"] || !sf.tables["loca"]) throw new Error("该字体未包含 TrueType glyf 轮廓表，无法执行数字微调。");
            const digitGids = findDigitGidsForSubfont(sf);
            if (i === 0) firstDigitCount = digitGids.size;
            if (digitGids.size === 0) {
                rebuiltSubfonts.push({
                    sfntVersion: sf.sfntVersion,
                    tables: Object.fromEntries(Object.keys(sf.tables).map(k => [k, sf.tables[k].bytes]))
                });
                continue;
            }
            const cacheKey = `${sf.tables["glyf"].offset}_${sf.tables["loca"].offset}_${digitGids.size}`;
            let glyfRes = glyfCache.get(cacheKey);
            if (!glyfRes) {
                glyfRes = rebuildGlyfAndLoca(sf, { targetGids: digitGids, sizeFactor, weightDelta, roundness });
                glyfCache.set(cacheKey, glyfRes);
            }
            if (!firstStats) firstStats = glyfRes;
            rebuiltSubfonts.push(updateMetricsAndGlobals(sf, glyfRes, {
                targetGids: digitGids, sizeFactor, extraSpacing: spacingDelta, weightDelta, clearGlobalHinting: false
            }));
        }
        if (firstDigitCount === 0) throw new Error("未在字体中检测到数字 0-9 字形！");
        const outBytes = container.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return {
            bytes: outBytes, isTTC: container.isTTC, subfontCount: rebuiltSubfonts.length,
            digitCount: firstDigitCount, avgWRatio: firstStats ? firstStats.avgWRatio : sizeFactor,
            avgHRatio: firstStats ? firstStats.avgHRatio : sizeFactor
        };
    }

    // ------------------------------------------------------------------------
    // Public API 3: Single Glyph Inspection & Parameterized Transform (glyph_modifier.py parity)
    // ------------------------------------------------------------------------
    function inspectGlyph(arrayBuffer, charInput) {
        const code = resolveCharToCode(charInput);
        if (code === null) throw new Error("请输入有效的单个字符或 Unicode 编码（如 永、A、U+6C38）");
        const container = parseFontContainer(arrayBuffer);
        const sf = container.subfonts[0];
        const gid = findGidForCode(sf, code);
        if (gid === 0) return { found: false, code, char: String.fromCodePoint(code), gid: 0 };

        const headView = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength);
        const upm = headView.getUint16(18, false);
        const isLongLoca = headView.getInt16(50, false) === 1;
        const locaView = new DataView(sf.tables["loca"].bytes.buffer, sf.tables["loca"].bytes.byteOffset, sf.tables["loca"].bytes.byteLength);
        const [gStart, gEnd] = getGlyphRange(locaView, isLongLoca, gid, sf.tables["glyf"].bytes.byteLength);
        const gv = new DataView(sf.tables["glyf"].bytes.buffer, sf.tables["glyf"].bytes.byteOffset, sf.tables["glyf"].bytes.byteLength);
        const numContours = gEnd > gStart ? gv.getInt16(gStart, false) : 0;
        const [aw, lsb] = readHmtxForGid(sf, gid);
        return {
            found: true, code, char: String.fromCodePoint(code), gid, upm, aw, lsb,
            isComposite: numContours < 0,
            contours: numContours,
            bbox: gEnd > gStart ? [gv.getInt16(gStart+2,false), gv.getInt16(gStart+4,false), gv.getInt16(gStart+6,false), gv.getInt16(gStart+8,false)] : [0,0,0,0]
        };
    }

    function transformSingleGlyphInFont(arrayBuffer, charInput, params) {
        const code = resolveCharToCode(charInput);
        if (code === null) throw new Error("请输入有效的目标字符或 Unicode 编码！");
        const scalePct = params.scalePct !== undefined ? params.scalePct : 100;
        const boldDelta = params.boldDelta || 0;
        const xOffset = params.xOffset || 0;
        const yOffset = params.yOffset || 0;
        const slantDeg = params.slantDeg || 0;
        const flipH = !!params.flipH;
        const flipV = !!params.flipV;
        const spacingDelta = params.spacingDelta || 0;
        const roundness = params.roundness || 0;

        const container = parseFontContainer(arrayBuffer);
        const glyfCache = new Map();
        const rebuiltSubfonts = [];
        let foundAny = false, lastSummary = null;

        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            if (!sf.tables["glyf"] || !sf.tables["loca"]) throw new Error("该字体未包含 TrueType glyf 轮廓表！");
            const gid = findGidForCode(sf, code);
            if (gid === 0) {
                rebuiltSubfonts.push({
                    sfntVersion: sf.sfntVersion,
                    tables: Object.fromEntries(Object.keys(sf.tables).map(k => [k, sf.tables[k].bytes]))
                });
                continue;
            }
            foundAny = true;

            const cacheKey = `${sf.tables["glyf"].offset}_${sf.tables["loca"].offset}_${gid}`;
            let glyfRes = glyfCache.get(cacheKey);
            if (!glyfRes) {
                const headView = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength);
                const isLongLoca = headView.getInt16(50, false) === 1;
                const locaView = new DataView(sf.tables["loca"].bytes.buffer, sf.tables["loca"].bytes.byteOffset, sf.tables["loca"].bytes.byteLength);
                const flat = decodeOrDecomposeGlyph(sf.tables["glyf"].bytes, locaView, isLongLoca, gid);
                if (flat.xs.length === 0) throw new Error(`字符「${String.fromCodePoint(code)}」为空白字形，没有可修改的轮廓。`);

                let minX = flat.xs[0], maxX = flat.xs[0], minY = flat.ys[0], maxY = flat.ys[0];
                for (let k = 1; k < flat.xs.length; k++) {
                    if (flat.xs[k] < minX) minX = flat.xs[k];
                    if (flat.xs[k] > maxX) maxX = flat.xs[k];
                    if (flat.ys[k] < minY) minY = flat.ys[k];
                    if (flat.ys[k] > maxY) maxY = flat.ys[k];
                }
                const cx = (minX + maxX) / 2.0, cy = (minY + maxY) / 2.0;
                const sfFactor = scalePct / 100.0;
                const tanSlant = slantDeg ? Math.tan((slantDeg * Math.PI) / 180.0) : 0;

                const newXs = new Int32Array(flat.xs.length);
                const newYs = new Int32Array(flat.ys.length);
                let start = 0;
                for (let c = 0; c < flat.endPts.length; c++) {
                    const end = flat.endPts[c];
                    const N = end - start + 1;
                    for (let j = 0; j < N; j++) {
                        const prevIdx = start + ((j - 1 + N) % N);
                        const currIdx = start + j;
                        const nextIdx = start + ((j + 1) % N);
                        const dx = flat.xs[nextIdx] - flat.xs[prevIdx];
                        const dy = flat.ys[nextIdx] - flat.ys[prevIdx];
                        const dist = Math.hypot(dx, dy);
                        let nx = 0, ny = 0;
                        if (dist >= 1e-5 && boldDelta !== 0) { nx = -dy / dist; ny = dx / dist; }

                        let bx = flat.xs[currIdx] + nx * boldDelta;
                        let by = flat.ys[currIdx] + ny * (boldDelta * 0.8);
                        let sx = cx + (bx - cx) * sfFactor;
                        let sy = cy + (by - cy) * sfFactor;
                        if (flipH) sx = cx - (sx - cx);
                        if (flipV) sy = cy - (sy - cy);
                        if (tanSlant !== 0) sx = sx + (sy - cy) * tanSlant;

                        newXs[currIdx] = Math.round(sx + xOffset);
                        newYs[currIdx] = Math.round(sy + yOffset);
                    }
                    start = end + 1;
                }

                const upm = headView.getUint16(18, false) || 1000;
                let finalEndPts = flat.endPts;
                let finalOnCurve = flat.onCurve;
                let finalXs = newXs;
                let finalYs = newYs;
                if (roundness > 0) {
                    const r = roundSimpleGlyphCorners(finalEndPts, finalOnCurve, finalXs, finalYs, roundness, upm * sfFactor);
                    finalEndPts = r.endPts;
                    finalOnCurve = r.onCurve;
                    finalXs = r.xs;
                    finalYs = r.ys;
                }

                const encoded = encodeSimpleGlyph(finalEndPts, finalOnCurve, finalXs, finalYs);
                encoded.pointCount = finalXs.length;
                encoded.contourCount = finalEndPts.length;
                const ovMap = new Map([[gid, encoded]]);
                glyfRes = rebuildGlyfAndLoca(sf, { customOverrideMap: ovMap });
                glyfCache.set(cacheKey, glyfRes);
                lastSummary = { gid, char: String.fromCodePoint(code), code, bbox: [encoded.xMin, encoded.yMin, encoded.xMax, encoded.yMax], points: finalXs.length };
            }

            const [origAw, origLsb] = readHmtxForGid(sf, gid);
            const newAw = Math.max(0, Math.round(origAw * (scalePct / 100.0)) + spacingDelta);
            const hmtxMap = new Map([[gid, [newAw, origLsb + xOffset]]]);
            rebuiltSubfonts.push(updateMetricsAndGlobals(sf, glyfRes, {
                customHmtxMap: hmtxMap, clearGlobalHinting: false
            }));
        }

        if (!foundAny) throw new Error(`字体中未找到字符「${String.fromCodePoint(code)}」(U+${code.toString(16).toUpperCase()})！`);
        const outBytes = container.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return { bytes: outBytes, isTTC: container.isTTC, subfontCount: rebuiltSubfonts.length, summary: lastSummary };
    }

    // ------------------------------------------------------------------------
    // Public API 4: Clone Glyph Contour (srcChar -> dstChar)
    // ------------------------------------------------------------------------
    function cloneGlyphInFont(arrayBuffer, srcCharInput, dstCharInput) {
        const srcCode = resolveCharToCode(srcCharInput);
        const dstCode = resolveCharToCode(dstCharInput);
        if (srcCode === null || dstCode === null) throw new Error("请输入有效的源字符和目标字符！");

        const container = parseFontContainer(arrayBuffer);
        const glyfCache = new Map();
        const rebuiltSubfonts = [];
        let cloned = false;

        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            const srcGid = findGidForCode(sf, srcCode);
            const dstGid = findGidForCode(sf, dstCode);
            if (srcGid === 0) throw new Error(`字体中未找到源字符「${String.fromCodePoint(srcCode)}」！`);
            if (dstGid === 0) throw new Error(`字体中未找到目标字符「${String.fromCodePoint(dstCode)}」！`);
            cloned = true;

            const cacheKey = `${sf.tables["glyf"].offset}_${srcGid}_${dstGid}`;
            let glyfRes = glyfCache.get(cacheKey);
            if (!glyfRes) {
                const headView = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength);
                const isLongLoca = headView.getInt16(50, false) === 1;
                const locaView = new DataView(sf.tables["loca"].bytes.buffer, sf.tables["loca"].bytes.byteOffset, sf.tables["loca"].bytes.byteLength);
                const flat = decodeOrDecomposeGlyph(sf.tables["glyf"].bytes, locaView, isLongLoca, srcGid);
                const encoded = encodeSimpleGlyph(flat.endPts, flat.onCurve, flat.xs, flat.ys);
                glyfRes = rebuildGlyfAndLoca(sf, { customOverrideMap: new Map([[dstGid, encoded]]) });
                glyfCache.set(cacheKey, glyfRes);
            }
            const [srcAw, srcLsb] = readHmtxForGid(sf, srcGid);
            rebuiltSubfonts.push(updateMetricsAndGlobals(sf, glyfRes, {
                customHmtxMap: new Map([[dstGid, [srcAw, srcLsb]]]), clearGlobalHinting: false
            }));
        }

        const outBytes = container.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return {
            bytes: outBytes, isTTC: container.isTTC, subfontCount: rebuiltSubfonts.length,
            srcChar: String.fromCodePoint(srcCode), dstChar: String.fromCodePoint(dstCode), cloned
        };
    }

    // ------------------------------------------------------------------------
    // Public API 5: Apply Binary Image Mask to Target Character (Image-to-Glyph)
    // ------------------------------------------------------------------------
    function applyImageMaskToFont(arrayBuffer, charInput, mask, W, H, options = {}) {
        const code = resolveCharToCode(charInput);
        if (code === null) throw new Error("请输入要替换的目标字符（如 ★、♥、A、永 或 U+2605）！");
        const paddingPct = options.paddingPct !== undefined ? options.paddingPct : 0.08;
        const simplifyEps = options.simplifyEps !== undefined ? options.simplifyEps : 1.2;

        const container = parseFontContainer(arrayBuffer);
        const glyfCache = new Map();
        const rebuiltSubfonts = [];
        let stats = null;

        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            if (!sf.tables["glyf"] || !sf.tables["loca"]) throw new Error("该字体未包含 TrueType glyf 轮廓表！");
            const gid = findGidForCode(sf, code);
            if (gid === 0) throw new Error(`字体中未找到目标字符「${String.fromCodePoint(code)}」(U+${code.toString(16).toUpperCase()})，请换一个字体已包含的字符！`);

            const headView = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength);
            const upm = headView.getUint16(18, false);
            const cacheKey = `${sf.tables["glyf"].offset}_${gid}_${upm}`;

            let cached = glyfCache.get(cacheKey);
            if (!cached) {
                const imgGlyph = buildGlyphFromBinaryMask(mask, W, H, upm, null, paddingPct, simplifyEps);
                const glyfRes = rebuildGlyfAndLoca(sf, { customOverrideMap: new Map([[gid, imgGlyph.encoded]]) });
                cached = { glyfRes, imgGlyph };
                glyfCache.set(cacheKey, cached);
                stats = {
                    char: String.fromCodePoint(code), code, gid, upm,
                    contours: imgGlyph.contourCount, points: imgGlyph.pointCount, aw: imgGlyph.aw
                };
            }

            rebuiltSubfonts.push(updateMetricsAndGlobals(sf, cached.glyfRes, {
                customHmtxMap: new Map([[gid, [cached.imgGlyph.aw, cached.imgGlyph.lsb]]]),
                clearGlobalHinting: false
            }));
        }

        const outBytes = container.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return { bytes: outBytes, isTTC: container.isTTC, subfontCount: rebuiltSubfonts.length, stats };
    }

    // ------------------------------------------------------------------------
    // Public API 6: Merge Multiple TTF Buffers into TTC + Store ZIP Builder
    // ------------------------------------------------------------------------
    function mergeTTFBuffersToTTC(buffers, shareTables = true) {
        const fontObjs = [];
        for (const buf of buffers) {
            const c = parseFontContainer(buf);
            for (const sf of c.subfonts) {
                const tbls = {};
                for (const tag of Object.keys(sf.tables)) tbls[tag] = sf.tables[tag].bytes;
                fontObjs.push({ sfntVersion: sf.sfntVersion, tables: tbls });
            }
        }
        return assembleTTC(fontObjs, shareTables);
    }

    function buildStoreZip(items) {
        // items: [{ name: string, bytes: Uint8Array }]
        const parts = [];
        const centralEntries = [];
        let offset = 0;
        function utf8Encode(str) {
            if (typeof TextEncoder !== "undefined") return new TextEncoder().encode(str);
            const out = [];
            for (let i = 0; i < str.length; i++) {
                let c = str.charCodeAt(i);
                if (c >= 0xD800 && c <= 0xDBFF && i + 1 < str.length) {
                    const lo = str.charCodeAt(++i);
                    c = ((c - 0xD800) << 10) + (lo - 0xDC00) + 0x10000;
                }
                if (c < 0x80) out.push(c);
                else if (c < 0x800) out.push(0xC0 | (c >> 6), 0x80 | (c & 0x3F));
                else if (c < 0x10000) out.push(0xE0 | (c >> 12), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
                else out.push(0xF0 | (c >> 18), 0x80 | ((c >> 12) & 0x3F), 0x80 | ((c >> 6) & 0x3F), 0x80 | (c & 0x3F));
            }
            return new Uint8Array(out);
        }
        const encoder = { encode: utf8Encode };

        // CRC32 table for valid ZIP
        const crcTable = new Uint32Array(256);
        for (let n = 0; n < 256; n++) {
            let c = n;
            for (let k = 0; k < 8; k++) c = (c & 1) ? (0xedb88320 ^ (c >>> 1)) : (c >>> 1);
            crcTable[n] = c >>> 0;
        }
        function crc32(bytes) {
            let crc = 0xFFFFFFFF;
            for (let i = 0; i < bytes.length; i++) crc = crcTable[(crc ^ bytes[i]) & 0xFF] ^ (crc >>> 8);
            return (crc ^ 0xFFFFFFFF) >>> 0;
        }

        for (const item of items) {
            const nameBytes = encoder.encode(item.name);
            const data = item.bytes instanceof Uint8Array ? item.bytes : new Uint8Array(item.bytes);
            const crc = crc32(data);

            const localHeader = new Uint8Array(30 + nameBytes.length);
            const lv = new DataView(localHeader.buffer);
            lv.setUint32(0, 0x04034b50, true);
            lv.setUint16(4, 20, true);
            lv.setUint16(6, 0x0800, true); // UTF-8 filename flag
            lv.setUint16(8, 0, true);
            lv.setUint32(14, crc, true);
            lv.setUint32(18, data.byteLength, true);
            lv.setUint32(22, data.byteLength, true);
            lv.setUint16(26, nameBytes.length, true);
            localHeader.set(nameBytes, 30);

            const cHeader = new Uint8Array(46 + nameBytes.length);
            const cv = new DataView(cHeader.buffer);
            cv.setUint32(0, 0x02014b50, true);
            cv.setUint16(4, 20, true);
            cv.setUint16(6, 20, true);
            cv.setUint16(8, 0x0800, true); // UTF-8 filename flag
            cv.setUint16(10, 0, true);
            cv.setUint32(16, crc, true);
            cv.setUint32(20, data.byteLength, true);
            cv.setUint32(24, data.byteLength, true);
            cv.setUint16(28, nameBytes.length, true);
            cv.setUint32(42, offset, true);
            cHeader.set(nameBytes, 46);

            parts.push(localHeader, data);
            centralEntries.push(cHeader);
            offset += localHeader.byteLength + data.byteLength;
        }

        const centralStart = offset;
        let centralSize = 0;
        for (const c of centralEntries) { parts.push(c); centralSize += c.byteLength; }

        const eocd = new Uint8Array(22);
        const ev = new DataView(eocd.buffer);
        ev.setUint32(0, 0x06054b50, true);
        ev.setUint16(8, items.length, true);
        ev.setUint16(10, items.length, true);
        ev.setUint32(12, centralSize, true);
        ev.setUint32(16, centralStart, true);
        parts.push(eocd);

        let total = 0;
        for (const p of parts) total += p.byteLength;
        const zipBytes = new Uint8Array(total);
        let wp = 0;
        for (const p of parts) { zipBytes.set(p, wp); wp += p.byteLength; }
        return zipBytes;
    }

    // ------------------------------------------------------------------------
    // Public API 7: Deep Quality Inspection (tables, fvar, hinting, color, composite)
    // ------------------------------------------------------------------------
    function deepInspect(arrayBuffer) {
        const container = parseFontContainer(arrayBuffer);
        const sha256 = sha256Hex(arrayBuffer);
        const requiredTables = ["head", "hhea", "maxp", "OS/2", "cmap", "name", "post"];
        const subReports = [];

        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            const tags = Object.keys(sf.tables);
            const missing = requiredTables.filter(t => !sf.tables[t]);
            const hasGlyf = !!sf.tables["glyf"];
            const hasCff = !!sf.tables["CFF "] || !!sf.tables["CFF2"];
            if (!hasGlyf && !hasCff) missing.push("glyf/CFF");

            const isVariable = !!sf.tables["fvar"];
            const hasHinting = !!sf.tables["fpgm"] || !!sf.tables["prep"];
            const hasColor = !!sf.tables["COLR"] || !!sf.tables["CBDT"] || !!sf.tables["sbix"] || !!sf.tables["SVG "];

            let compositeCount = 0;
            if (hasGlyf && sf.tables["loca"] && sf.tables["head"] && sf.tables["maxp"]) {
                const hv = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength);
                const mv = new DataView(sf.tables["maxp"].bytes.buffer, sf.tables["maxp"].bytes.byteOffset, sf.tables["maxp"].bytes.byteLength);
                const lv = new DataView(sf.tables["loca"].bytes.buffer, sf.tables["loca"].bytes.byteOffset, sf.tables["loca"].bytes.byteLength);
                const gv = new DataView(sf.tables["glyf"].bytes.buffer, sf.tables["glyf"].bytes.byteOffset, sf.tables["glyf"].bytes.byteLength);
                const nG = mv.getUint16(4, false);
                const isLong = hv.getInt16(50, false) === 1;
                for (let g = 0; g < nG; g++) {
                    const [s, e] = getGlyphRange(lv, isLong, g, sf.tables["glyf"].bytes.byteLength);
                    if (e > s && gv.getInt16(s, false) < 0) compositeCount++;
                }
            }

            let status = "PASSED";
            if (missing.length > 0) status = "ERROR";
            else if (hasCff || isVariable) status = "WARNING";

            subReports.push({
                index: i, status, tableCount: tags.length, missingTables: missing,
                outlineFormat: hasGlyf ? "TrueType (glyf)" : (hasCff ? "OpenType (CFF)" : "未知"),
                isVariable, hasHinting, hasColor, compositeCount
            });
        }
        return { isTTC: container.isTTC, subfontCount: container.subfonts.length, sha256, subReports };
    }


    // ------------------------------------------------------------------------
    // Public API 8: Parse Font Metadata (TTF & TTC name/upm/glyphCount)
    // ------------------------------------------------------------------------
    function decodeNameRecord(bytes, offset, length, platformID) {
        if (offset + length > bytes.byteLength) return "";
        let str = "";
        if (platformID === 3 || platformID === 0) {
            const view = new DataView(bytes.buffer, bytes.byteOffset, bytes.byteLength);
            for (let i = 0; i + 1 < length; i += 2) {
                const ch = view.getUint16(offset + i, false);
                if (ch !== 0) str += String.fromCharCode(ch);
            }
        } else {
            for (let i = 0; i < length; i++) {
                const ch = bytes[offset + i];
                if (ch !== 0) str += String.fromCharCode(ch);
            }
        }
        return str.trim();
    }

    function parseSubfontMeta(sf, index, fallbackName) {
        let upm = 1000, glyphCount = 0;
        if (sf.tables["head"] && sf.tables["head"].bytes.byteLength >= 20) {
            upm = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength).getUint16(18, false);
        }
        if (sf.tables["maxp"] && sf.tables["maxp"].bytes.byteLength >= 6) {
            glyphCount = new DataView(sf.tables["maxp"].bytes.buffer, sf.tables["maxp"].bytes.byteOffset, sf.tables["maxp"].bytes.byteLength).getUint16(4, false);
        }
        let family = "", subfamily = "Regular", fullName = "", psName = "";
        if (sf.tables["name"] && sf.tables["name"].bytes.byteLength >= 6) {
            const nb = sf.tables["name"].bytes;
            const nv = new DataView(nb.buffer, nb.byteOffset, nb.byteLength);
            const count = nv.getUint16(2, false);
            const strOff = nv.getUint16(4, false);
            const pick = {};
            for (let i = 0; i < count; i++) {
                const rec = 6 + i * 12;
                if (rec + 12 > nb.byteLength) break;
                const pid = nv.getUint16(rec, false);
                const lid = nv.getUint16(rec + 4, false);
                const nid = nv.getUint16(rec + 6, false);
                const len = nv.getUint16(rec + 8, false);
                const off = nv.getUint16(rec + 10, false);
                if (nid !== 1 && nid !== 2 && nid !== 4 && nid !== 6 && nid !== 16 && nid !== 17) continue;
                const val = decodeNameRecord(nb, strOff + off, len, pid);
                if (!val) continue;
                const priority = (pid === 3 && (lid === 0x0804 || lid === 0x0404)) ? 4 : (pid === 3 && lid === 0x0409 ? 3 : (pid === 3 ? 2 : 1));
                if (!pick[nid] || priority > pick[nid].p) pick[nid] = { p: priority, v: val };
            }
            family = (pick[16] && pick[16].v) || (pick[1] && pick[1].v) || fallbackName || `Font_${index + 1}`;
            subfamily = (pick[17] && pick[17].v) || (pick[2] && pick[2].v) || "Regular";
            fullName = (pick[4] && pick[4].v) || `${family} ${subfamily}`;
            psName = (pick[6] && pick[6].v) || "";
        }
        const outlineFormat = sf.tables["glyf"] ? "TrueType (glyf)" : ((sf.tables["CFF "] || sf.tables["CFF2"]) ? "OpenType (CFF)" : "未知");

        // Read original font typographic metrics (OS/2, hhea, post, hmtx fallback)
        let weightClass = 400, widthClass = 5, avgCharWidth = 0, capHeight = 0, xHeight = 0;
        if (sf.tables["OS/2"] && sf.tables["OS/2"].bytes.byteLength >= 8) {
            const ob = sf.tables["OS/2"].bytes;
            const ov = new DataView(ob.buffer, ob.byteOffset, ob.byteLength);
            const os2Ver = ov.getUint16(0, false);
            avgCharWidth = ov.getInt16(2, false);
            const wc = ov.getUint16(4, false);
            if (wc >= 100 && wc <= 1000) weightClass = wc;
            const wdc = ov.getUint16(6, false);
            if (wdc >= 1 && wdc <= 9) widthClass = wdc;
            if (os2Ver >= 2 && ob.byteLength >= 90) {
                xHeight = ov.getInt16(86, false);
                capHeight = ov.getInt16(88, false);
            }
        }
        let ascender = Math.round(upm * 0.8), descender = -Math.round(upm * 0.2), lineGap = 0;
        if (sf.tables["hhea"] && sf.tables["hhea"].bytes.byteLength >= 10) {
            const hb = sf.tables["hhea"].bytes;
            const hv = new DataView(hb.buffer, hb.byteOffset, hb.byteLength);
            ascender = hv.getInt16(4, false);
            descender = hv.getInt16(6, false);
            lineGap = hv.getInt16(8, false);
        }
        if (avgCharWidth <= 0 && sf.tables["hmtx"] && sf.tables["hhea"] && glyphCount > 1) {
            const numH = new DataView(sf.tables["hhea"].bytes.buffer, sf.tables["hhea"].bytes.byteOffset, sf.tables["hhea"].bytes.byteLength).getUint16(34, false);
            const hmtxV = new DataView(sf.tables["hmtx"].bytes.buffer, sf.tables["hmtx"].bytes.byteOffset, sf.tables["hmtx"].bytes.byteLength);
            const sampleN = Math.min(numH, 256);
            let sumAw = 0, cntAw = 0;
            for (let g = 1; g < sampleN; g++) {
                const aw = hmtxV.getUint16(g * 4, false);
                if (aw > 0) { sumAw += aw; cntAw++; }
            }
            if (cntAw > 0) avgCharWidth = Math.round(sumAw / cntAw);
        }
        let italicAngle = 0;
        if (sf.tables["post"] && sf.tables["post"].bytes.byteLength >= 8) {
            const pb = sf.tables["post"].bytes;
            const pv = new DataView(pb.buffer, pb.byteOffset, pb.byteLength);
            italicAngle = Math.round((pv.getInt32(4, false) / 65536.0) * 10) / 10;
        }
        const weightNames = {
            100: "Thin 极细", 200: "ExtraLight 特细", 300: "Light 细体",
            400: "Regular 常规", 500: "Medium 中等", 600: "SemiBold 中粗",
            700: "Bold 粗体", 800: "ExtraBold 特粗", 900: "Black 黑体"
        };
        const nearestW = Math.max(100, Math.min(900, Math.round(weightClass / 100) * 100));
        const weightLabel = weightNames[nearestW] || "Regular 常规";

        return {
            index,
            family: family || fallbackName || `Font_${index + 1}`,
            subfamily,
            fullName: fullName || family || `Font_${index + 1}`,
            psName,
            upm,
            glyphCount,
            outlineFormat,
            tableCount: Object.keys(sf.tables).length,
            weightClass,
            weightLabel,
            widthClass,
            avgCharWidth,
            ascender,
            descender,
            lineGap,
            capHeight,
            xHeight,
            italicAngle
        };
    }

    function parseMetadata(arrayBuffer, filename = "") {
        const container = parseFontContainer(arrayBuffer);
        const base = filename ? filename.replace(/\.[^.]+$/, "") : "Font";
        const fonts = container.subfonts.map((sf, idx) => parseSubfontMeta(sf, idx, base));
        return {
            filename,
            isTTC: container.isTTC,
            fontCount: fonts.length,
            fonts
        };
    }

    // ------------------------------------------------------------------------
    // Public API 9: Extract Subfont(s) from TTC as valid standalone TTF
    // ------------------------------------------------------------------------
    function extractSubfontTTF(arrayBuffer, index = 0) {
        const container = parseFontContainer(arrayBuffer);
        if (index < 0 || index >= container.subfonts.length) throw new Error("子字体索引越界");
        const sf = container.subfonts[index];
        const tbls = {};
        for (const tag of Object.keys(sf.tables)) tbls[tag] = sf.tables[tag].bytes;
        const meta = parseSubfontMeta(sf, index, `Subfont_${index + 1}`);
        const safeName = (meta.psName || meta.fullName || `Subfont_${index + 1}`).replace(/[^\w\u4e00-\u9fa5.-]+/g, "_");
        return {
            index,
            name: `${safeName}.ttf`,
            fullName: meta.fullName,
            family: meta.family,
            subfamily: meta.subfamily,
            bytes: assembleSingleTTF({ sfntVersion: sf.sfntVersion, tables: tbls })
        };
    }

    function splitTTC(arrayBuffer, selectedIndices = null) {
        const container = parseFontContainer(arrayBuffer);
        if (!container.isTTC) throw new Error("该文件不是 TTC 字体合集文件！");
        const indices = (selectedIndices && selectedIndices.length)
            ? selectedIndices
            : container.subfonts.map((_, i) => i);
        const usedNames = new Set();
        const out = [];
        for (const idx of indices) {
            const item = extractSubfontTTF(arrayBuffer, idx);
            let finalName = item.name;
            let suffix = 2;
            while (usedNames.has(finalName.toLowerCase())) {
                finalName = item.name.replace(/\.ttf$/i, `_${suffix++}.ttf`);
            }
            usedNames.add(finalName.toLowerCase());
            item.name = finalName;
            out.push(item);
        }
        return out;
    }

    function previewBytesForCoreText(arrayBuffer) {
        const container = parseFontContainer(arrayBuffer);
        if (!container.isTTC) return new Uint8Array(arrayBuffer);
        return extractSubfontTTF(arrayBuffer, 0).bytes;
    }

    // ------------------------------------------------------------------------
    // Public API 10: Mix / Fuse Auxiliary Font (Latin/Digits/Punct) into Main Font
    // ------------------------------------------------------------------------
    function mixFonts(mainBuffer, auxBuffer, options = {}) {
        const replaceLatin = options.replaceLatin !== false;
        const replaceDigits = options.replaceDigits !== false;
        const replacePunct = options.replacePunct !== false;
        const replaceFullwidth = !!options.replaceFullwidth;
        const scalePct = options.scalePct !== undefined ? options.scalePct : 100;
        const yOffset = options.yOffset || 0;

        const targetCodes = [];
        if (replaceDigits) {
            for (let c = 0x30; c <= 0x39; c++) targetCodes.push(c);
        }
        if (replaceLatin) {
            for (let c = 0x41; c <= 0x5A; c++) targetCodes.push(c);
            for (let c = 0x61; c <= 0x7A; c++) targetCodes.push(c);
        }
        if (replacePunct) {
            for (let c = 0x21; c <= 0x2F; c++) targetCodes.push(c);
            for (let c = 0x3A; c <= 0x40; c++) targetCodes.push(c);
            for (let c = 0x5B; c <= 0x60; c++) targetCodes.push(c);
            for (let c = 0x7B; c <= 0x7E; c++) targetCodes.push(c);
        }
        if (replaceFullwidth) {
            for (let c = 0xFF01; c <= 0xFF5E; c++) targetCodes.push(c);
        }
        if (targetCodes.length === 0) throw new Error("请至少勾选一项要移植的字符范围（字母/数字/标点）！");

        const mainContainer = parseFontContainer(mainBuffer);
        const auxContainer = parseFontContainer(auxBuffer);
        const auxSf = auxContainer.subfonts[0];
        if (!auxSf.tables["glyf"] || !auxSf.tables["loca"]) {
            throw new Error("辅助字体不包含 TrueType glyf 轮廓表，无法移植！");
        }

        const auxHeadView = new DataView(auxSf.tables["head"].bytes.buffer, auxSf.tables["head"].bytes.byteOffset, auxSf.tables["head"].bytes.byteLength);
        const auxUpm = auxHeadView.getUint16(18, false) || 1000;
        const auxIsLong = auxHeadView.getInt16(50, false) === 1;
        const auxLocaView = new DataView(auxSf.tables["loca"].bytes.buffer, auxSf.tables["loca"].bytes.byteOffset, auxSf.tables["loca"].bytes.byteLength);

        // Pre-decode all requested aux glyphs once
        const auxGlyphCache = new Map();
        for (const cp of targetCodes) {
            const auxGid = findGidForCode(auxSf, cp);
            if (auxGid === 0) continue;
            const flat = decodeOrDecomposeGlyph(auxSf.tables["glyf"].bytes, auxLocaView, auxIsLong, auxGid);
            if (flat.xs.length === 0) continue;
            const [aw, lsb] = readHmtxForGid(auxSf, auxGid);
            auxGlyphCache.set(cp, { flat, aw, lsb });
        }
        if (auxGlyphCache.size === 0) {
            throw new Error("辅助字体中未找到所选范围的有效字形！");
        }

        const glyfCache = new Map();
        const rebuiltSubfonts = [];
        let firstReplacedCount = 0;

        for (let i = 0; i < mainContainer.subfonts.length; i++) {
            const sf = mainContainer.subfonts[i];
            if (!sf.tables["glyf"] || !sf.tables["loca"]) {
                throw new Error("主字体不包含 TrueType glyf 轮廓表，无法执行混搭融合！");
            }
            const mainHeadView = new DataView(sf.tables["head"].bytes.buffer, sf.tables["head"].bytes.byteOffset, sf.tables["head"].bytes.byteLength);
            const mainUpm = mainHeadView.getUint16(18, false) || 1000;
            const totalScale = (mainUpm / auxUpm) * (scalePct / 100.0);

            const hmtxMap = new Map();
            const cacheKey = `${sf.tables["glyf"].offset}_${sf.tables["loca"].offset}_${mainUpm}`;
            let cached = glyfCache.get(cacheKey);

            if (!cached) {
                const overrideMap = new Map();
                for (const [cp, auxObj] of auxGlyphCache.entries()) {
                    const mainGid = findGidForCode(sf, cp);
                    if (mainGid === 0) continue;
                    const n = auxObj.flat.xs.length;
                    const newXs = new Int32Array(n);
                    const newYs = new Int32Array(n);
                    for (let k = 0; k < n; k++) {
                        newXs[k] = Math.round(auxObj.flat.xs[k] * totalScale);
                        newYs[k] = Math.round(auxObj.flat.ys[k] * totalScale) + yOffset;
                    }
                    const encoded = encodeSimpleGlyph(auxObj.flat.endPts, auxObj.flat.onCurve, newXs, newYs);
                    overrideMap.set(mainGid, encoded);
                    hmtxMap.set(mainGid, [Math.round(auxObj.aw * totalScale), Math.round(auxObj.lsb * totalScale)]);
                }
                const glyfRes = rebuildGlyfAndLoca(sf, { customOverrideMap: overrideMap });
                cached = { glyfRes, hmtxMap, count: overrideMap.size };
                glyfCache.set(cacheKey, cached);
            }
            if (i === 0) firstReplacedCount = cached.count;

            rebuiltSubfonts.push(updateMetricsAndGlobals(sf, cached.glyfRes, {
                customHmtxMap: cached.hmtxMap,
                clearGlobalHinting: false
            }));
        }

        if (firstReplacedCount === 0) {
            throw new Error("主字体与辅助字体在所选字符范围内没有共同字符！");
        }

        const outBytes = mainContainer.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return {
            bytes: outBytes,
            isTTC: mainContainer.isTTC,
            subfontCount: rebuiltSubfonts.length,
            replacedCount: firstReplacedCount
        };
    }

    // ------------------------------------------------------------------------
    // Public API 11: Read & Edit OpenType `name` Table (Family / Version / Copyright)
    // ------------------------------------------------------------------------
    function getFontNames(arrayBuffer) {
        const container = parseFontContainer(arrayBuffer);
        const sf = container.subfonts[0];
        const meta = parseSubfontMeta(sf, 0, "Font");
        let version = "Version 1.000", copyright = "";
        if (sf.tables["name"] && sf.tables["name"].bytes.byteLength >= 6) {
            const nb = sf.tables["name"].bytes;
            const nv = new DataView(nb.buffer, nb.byteOffset, nb.byteLength);
            const count = nv.getUint16(2, false);
            const strOff = nv.getUint16(4, false);
            for (let i = 0; i < count; i++) {
                const rec = 6 + i * 12;
                if (rec + 12 > nb.byteLength) break;
                const pid = nv.getUint16(rec, false);
                const nid = nv.getUint16(rec + 6, false);
                const len = nv.getUint16(rec + 8, false);
                const off = nv.getUint16(rec + 10, false);
                if (nid === 5 && !version.startsWith("Version ")) {
                    const v = decodeNameRecord(nb, strOff + off, len, pid);
                    if (v) version = v;
                } else if (nid === 5) {
                    const v = decodeNameRecord(nb, strOff + off, len, pid);
                    if (v) version = v;
                } else if (nid === 0) {
                    const c = decodeNameRecord(nb, strOff + off, len, pid);
                    if (c && (!copyright || pid === 3)) copyright = c;
                }
            }
        }
        return {
            isTTC: container.isTTC,
            subfontCount: container.subfonts.length,
            family: meta.family,
            subfamily: meta.subfamily,
            fullName: meta.fullName,
            psName: meta.psName || meta.family.replace(/[^A-Za-z0-9_-]+/g, ""),
            version,
            copyright
        };
    }

    function encodeUTF16BE(str) {
        const out = new Uint8Array(str.length * 2);
        const dv = new DataView(out.buffer);
        for (let i = 0; i < str.length; i++) {
            dv.setUint16(i * 2, str.charCodeAt(i), false);
        }
        return out;
    }

    function encodeMacASCII(str) {
        const bytes = [];
        for (let i = 0; i < str.length; i++) {
            const c = str.charCodeAt(i);
            bytes.push(c < 128 ? c : 0x3F);
        }
        return new Uint8Array(bytes);
    }

    function buildNameTable(nameMap) {
        // nameMap: { 0: copyright, 1: family, 2: subfamily, 3: uniqueId, 4: fullName, 5: version, 6: psName, 16: typoFamily, 17: typoSub }
        const records = [];
        const addRec = (pid, eid, lid, nid, bytes) => {
            if (!bytes || bytes.byteLength === 0) return;
            records.push({ pid, eid, lid, nid, bytes });
        };

        const ids = Object.keys(nameMap).map(Number).sort((a, b) => a - b);
        for (const nid of ids) {
            const val = String(nameMap[nid] || "").trim();
            if (!val) continue;
            const utf16 = encodeUTF16BE(val);
            // Windows English (0x0409) & Simplified Chinese (0x0804)
            addRec(3, 1, 0x0409, nid, utf16);
            addRec(3, 1, 0x0804, nid, utf16);
            // Mac Roman ASCII fallback (only if printable ASCII exists)
            const asciiStr = val.replace(/[^\x20-\x7E]/g, "").trim();
            if (asciiStr.length > 0) {
                addRec(1, 0, 0, nid, encodeMacASCII(asciiStr));
            }
        }

        // OpenType spec strictly requires sorting by (pid, eid, lid, nid)
        records.sort((a, b) => (a.pid - b.pid) || (a.eid - b.eid) || (a.lid - b.lid) || (a.nid - b.nid));

        const headerSize = 6 + records.length * 12;
        let strLen = 0;
        for (const r of records) strLen += r.bytes.byteLength;

        const out = new Uint8Array(headerSize + strLen);
        const dv = new DataView(out.buffer);
        dv.setUint16(0, 0, false); // format 0
        dv.setUint16(2, records.length, false);
        dv.setUint16(4, headerSize, false);

        let strOff = 0;
        for (let i = 0; i < records.length; i++) {
            const r = records[i];
            const pos = 6 + i * 12;
            dv.setUint16(pos, r.pid, false);
            dv.setUint16(pos + 2, r.eid, false);
            dv.setUint16(pos + 4, r.lid, false);
            dv.setUint16(pos + 6, r.nid, false);
            dv.setUint16(pos + 8, r.bytes.byteLength, false);
            dv.setUint16(pos + 10, strOff, false);
            out.set(r.bytes, headerSize + strOff);
            strOff += r.bytes.byteLength;
        }
        return out;
    }

    function editFontMetadata(arrayBuffer, newMeta) {
        const container = parseFontContainer(arrayBuffer);
        const family = String(newMeta.family || "").trim();
        if (!family) throw new Error("字体家族名称不能为空！");
        const subfamilyInput = String(newMeta.subfamily || "Regular").trim() || "Regular";
        const fullNameInput = String(newMeta.fullName || "").trim();
        const psNameInput = String(newMeta.psName || "").replace(/[^A-Za-z0-9_-]+/g, "");
        const version = String(newMeta.version || "Version 1.000").trim();
        const copyright = String(newMeta.copyright || "").trim();

        const rebuiltSubfonts = [];
        for (let i = 0; i < container.subfonts.length; i++) {
            const sf = container.subfonts[i];
            const origMeta = parseSubfontMeta(sf, i, family);
            const sub = container.isTTC ? (origMeta.subfamily || subfamilyInput) : subfamilyInput;
            const full = (!container.isTTC && fullNameInput) ? fullNameInput : `${family} ${sub}`;
            const rawPs = (!container.isTTC && psNameInput)
                ? psNameInput
                : `${(psNameInput || family).replace(/[^A-Za-z0-9_-]+/g, "") || "CustomFont"}-${sub.replace(/[^A-Za-z0-9_-]+/g, "") || "Regular"}${container.isTTC ? "_" + (i + 1) : ""}`;
            const psSafe = rawPs.slice(0, 63);
            const uniqueId = `${version};FontStudio;${psSafe}`;

            const nameBytes = buildNameTable({
                0: copyright,
                1: family,
                2: sub,
                3: uniqueId,
                4: full,
                5: version,
                6: psSafe,
                16: family,
                17: sub
            });

            const tbls = {};
            for (const tag of Object.keys(sf.tables)) tbls[tag] = sf.tables[tag].bytes;
            tbls["name"] = nameBytes;
            rebuiltSubfonts.push({ sfntVersion: sf.sfntVersion, tables: tbls });
        }

        const outBytes = container.isTTC ? assembleTTC(rebuiltSubfonts, true) : assembleSingleTTF(rebuiltSubfonts[0]);
        return {
            bytes: outBytes,
            isTTC: container.isTTC,
            subfontCount: rebuiltSubfonts.length,
            family,
            fullName: fullNameInput || `${family} ${subfamilyInput}`
        };
    }

    // ------------------------------------------------------------------------
    // Public API 12: Missing Glyph Coverage Checker (Avoid □□□ tofu blocks)
    // ------------------------------------------------------------------------
    function checkMissingChars(arrayBuffer, textToCheck) {
        const container = parseFontContainer(arrayBuffer);
        const sf = container.subfonts[0];
        const seen = new Set();
        const missingChars = [];
        let presentCount = 0;

        for (const ch of String(textToCheck || "")) {
            const cp = ch.codePointAt(0);
            if (cp === undefined || cp <= 0x20 || seen.has(cp)) continue;
            seen.add(cp);
            const gid = findGidForCode(sf, cp);
            if (gid > 0) {
                presentCount++;
            } else {
                missingChars.push({
                    char: ch,
                    codeHex: "U+" + cp.toString(16).toUpperCase().padStart(4, "0")
                });
            }
        }
        const totalUnique = seen.size;
        const missingCount = missingChars.length;
        const coveragePct = totalUnique > 0 ? (presentCount / totalUnique) * 100.0 : 100.0;
        return { totalUnique, presentCount, missingCount, coveragePct, missingChars };
    }

    return {
        parseMetadata,
        extractSubfontTTF,
        splitTTC,
        previewBytesForCoreText,
        scaleFont,
        modifyDigits,
        inspectGlyph,
        transformSingleGlyphInFont,
        cloneGlyphInFont,
        applyImageMaskToFont,
        mergeTTFBuffersToTTC,
        buildStoreZip,
        deepInspect,
        mixFonts,
        getFontNames,
        editFontMetadata,
        checkMissingChars,
        resolveCharToCode,
        sha256Hex,
        calcChecksum
    };
})();

if (typeof globalThis !== "undefined") {
    globalThis.TrueTypeEngine = TrueTypeEngine;
}
if (typeof module !== "undefined" && module.exports) {
    module.exports = TrueTypeEngine;
}
