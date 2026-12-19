// png_min.js — 极简 PNG 编解码（RGBA8，非隔行）
// 项目里没有装 pngjs，这里用 Node 自带的 zlib 手写一份，够用且零依赖。
const zlib = require("zlib");

function decode(buf) {
    if (buf.readUInt32BE(0) !== 0x89504e47) throw new Error("不是 PNG");
    let off = 8, w = 0, h = 0, bitDepth = 0, colorType = 0;
    const idat = [];
    let pal = null, trns = null;
    while (off < buf.length) {
        const len = buf.readUInt32BE(off);
        const type = buf.toString("ascii", off + 4, off + 8);
        const data = buf.subarray(off + 8, off + 8 + len);
        if (type === "IHDR") {
            w = data.readUInt32BE(0);
            h = data.readUInt32BE(4);
            bitDepth = data[8];
            colorType = data[9];
            if (bitDepth !== 8) throw new Error("只支持 8 位色深");
            if (colorType !== 6 && colorType !== 2 && colorType !== 3) throw new Error("只支持 RGBA/RGB/调色板");
        } else if (type === "PLTE") {
            pal = data;
        } else if (type === "tRNS") {
            trns = data;
        } else if (type === "IDAT") {
            idat.push(data);
        } else if (type === "IEND") {
            break;
        }
        off += 12 + len;
    }
    const bpp = colorType === 6 ? 4 : (colorType === 2 ? 3 : 1);
    const raw = zlib.inflateSync(Buffer.concat(idat));
    const stride = w * bpp;
    const out = Buffer.alloc(w * h * 4);
    let prev = Buffer.alloc(stride);
    for (let y = 0; y < h; y++) {
        const f = raw[y * (stride + 1)];
        const line = raw.subarray(y * (stride + 1) + 1, (y + 1) * (stride + 1));
        const cur = Buffer.alloc(stride);
        for (let i = 0; i < stride; i++) {
            const a = i >= bpp ? cur[i - bpp] : 0;
            const b = prev[i];
            const c = i >= bpp ? prev[i - bpp] : 0;
            let v = line[i];
            if (f === 1) v += a;
            else if (f === 2) v += b;
            else if (f === 3) v += (a + b) >> 1;
            else if (f === 4) {
                const p = a + b - c;
                const pa = Math.abs(p - a), pb = Math.abs(p - b), pc = Math.abs(p - c);
                v += (pa <= pb && pa <= pc) ? a : (pb <= pc ? b : c);
            }
            cur[i] = v & 0xff;
        }
        for (let x = 0; x < w; x++) {
            const o = (y * w + x) * 4;
            if (colorType === 3) {
                const idx = cur[x];
                out[o] = pal[idx * 3];
                out[o + 1] = pal[idx * 3 + 1];
                out[o + 2] = pal[idx * 3 + 2];
                out[o + 3] = trns && idx < trns.length ? trns[idx] : 255;
                continue;
            }
            out[o] = cur[x * bpp];
            out[o + 1] = cur[x * bpp + 1];
            out[o + 2] = cur[x * bpp + 2];
            out[o + 3] = bpp === 4 ? cur[x * bpp + 3] : 255;
        }
        prev = cur;
    }
    return { w, h, data: out };
}

function crc32(buf) {
    let c, crc = 0xffffffff;
    for (let n = 0; n < buf.length; n++) {
        c = (crc ^ buf[n]) & 0xff;
        for (let k = 0; k < 8; k++) c = c & 1 ? 0xedb88320 ^ (c >>> 1) : c >>> 1;
        crc = (crc >>> 8) ^ c;
    }
    return (crc ^ 0xffffffff) >>> 0;
}

function chunk(type, data) {
    const len = Buffer.alloc(4);
    len.writeUInt32BE(data.length);
    const td = Buffer.concat([Buffer.from(type, "ascii"), data]);
    const crc = Buffer.alloc(4);
    crc.writeUInt32BE(crc32(td));
    return Buffer.concat([len, td, crc]);
}

function encode(w, h, rgba) {
    const ihdr = Buffer.alloc(13);
    ihdr.writeUInt32BE(w, 0);
    ihdr.writeUInt32BE(h, 4);
    ihdr[8] = 8;   // bit depth
    ihdr[9] = 6;   // RGBA
    const stride = w * 4;
    const raw = Buffer.alloc((stride + 1) * h);
    for (let y = 0; y < h; y++) {
        raw[y * (stride + 1)] = 0;   // filter none
        rgba.copy(raw, y * (stride + 1) + 1, y * stride, (y + 1) * stride);
    }
    return Buffer.concat([
        Buffer.from([0x89, 0x50, 0x4e, 0x47, 0x0d, 0x0a, 0x1a, 0x0a]),
        chunk("IHDR", ihdr),
        chunk("IDAT", zlib.deflateSync(raw, { level: 9 })),
        chunk("IEND", Buffer.alloc(0)),
    ]);
}

/** 取 alpha>阈值 的包围盒（无内容返回 null） */
function bbox(img, alphaMin = 8) {
    let x0 = 1e9, y0 = 1e9, x1 = -1, y1 = -1;
    for (let y = 0; y < img.h; y++) {
        for (let x = 0; x < img.w; x++) {
            if (img.data[(y * img.w + x) * 4 + 3] > alphaMin) {
                if (x < x0) x0 = x;
                if (x > x1) x1 = x;
                if (y < y0) y0 = y;
                if (y > y1) y1 = y;
            }
        }
    }
    return x1 < 0 ? null : { x0, y0, x1, y1 };
}

module.exports = { decode, encode, bbox };
