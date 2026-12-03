-- Reads a PNG's pixels, for tests that check what an image holds (where its
-- art reaches, how dark its edge is). 8-bit, not interlaced: gray, gray with
-- alpha, RGB and RGBA, which is everything tools/make_*.py saves.
--   local img = require("png").read("Media/portrait-dragon.png")
--   img.width, img.height, img:get(x, y) -> r, g, b, a (x, y from 0, top left)

local bit = require("bit")
local band, bor, lshift, rshift = bit.band, bit.bor, bit.lshift, bit.rshift

local PNG = {}

local LBASE = { 3, 4, 5, 6, 7, 8, 9, 10, 11, 13, 15, 17, 19, 23, 27, 31, 35, 43, 51, 59, 67, 83, 99, 115,
                131, 163, 195, 227, 258 }
local LEXT = { 0, 0, 0, 0, 0, 0, 0, 0, 1, 1, 1, 1, 2, 2, 2, 2, 3, 3, 3, 3, 4, 4, 4, 4, 5, 5, 5, 5, 0 }
local DBASE = { 1, 2, 3, 4, 5, 7, 9, 13, 17, 25, 33, 49, 65, 97, 129, 193, 257, 385, 513, 769, 1025, 1537,
                2049, 3073, 4097, 6145, 8193, 12289, 16385, 24577 }
local DEXT = { 0, 0, 0, 0, 1, 1, 2, 2, 3, 3, 4, 4, 5, 5, 6, 6, 7, 7, 8, 8, 9, 9, 10, 10, 11, 11, 12, 12, 13, 13 }
local ORDER = { 16, 17, 18, 0, 8, 7, 9, 6, 10, 5, 11, 4, 12, 3, 13, 2, 14, 1, 15 }

-- A canonical Huffman table from code lengths (lengths[0..n-1]).
local function huffman(lengths, n)
    local count, symbol, offs = {}, {}, {}
    for i = 0, 15 do count[i] = 0 end
    for s = 0, n - 1 do count[lengths[s]] = count[lengths[s]] + 1 end
    offs[1] = 0
    for i = 1, 14 do offs[i + 1] = offs[i] + count[i] end
    for s = 0, n - 1 do
        local l = lengths[s]
        if l ~= 0 then
            symbol[offs[l]] = s
            offs[l] = offs[l] + 1
        end
    end
    return { count = count, symbol = symbol }
end

-- zlib's deflate stream from data at pos: the bytes, as a table from 1.
local function inflate(data, pos)
    local out, n = {}, 0
    local buf, cnt = 0, 0

    local function bits(k)
        while cnt < k do
            buf = bor(buf, lshift(data:byte(pos), cnt))
            pos = pos + 1
            cnt = cnt + 8
        end
        local v = band(buf, lshift(1, k) - 1)
        buf = rshift(buf, k)
        cnt = cnt - k
        return v
    end

    local function decode(h)
        local code, first, index = 0, 0, 0
        for len = 1, 15 do
            code = bor(code, bits(1))
            local c = h.count[len]
            if code - c < first then return h.symbol[index + code - first] end
            index = index + c
            first = lshift(first + c, 1)
            code = lshift(code, 1)
        end
        error("png: bad Huffman code")
    end

    local function codes(lit, dist)
        while true do
            local sym = decode(lit)
            if sym < 256 then
                n = n + 1
                out[n] = sym
            elseif sym == 256 then
                return
            else
                sym = sym - 256
                local len = LBASE[sym] + bits(LEXT[sym])
                local d = decode(dist) + 1
                local back = DBASE[d] + bits(DEXT[d])
                for _ = 1, len do
                    n = n + 1
                    out[n] = out[n - back]
                end
            end
        end
    end

    local fixedLit, fixedDist
    repeat
        local final = bits(1)
        local kind = bits(2)
        if kind == 0 then
            buf, cnt = 0, 0
            local len = data:byte(pos) + 256 * data:byte(pos + 1)
            pos = pos + 4
            for i = 0, len - 1 do
                n = n + 1
                out[n] = data:byte(pos + i)
            end
            pos = pos + len
        elseif kind == 1 then
            if not fixedLit then
                local l = {}
                for s = 0, 143 do l[s] = 8 end
                for s = 144, 255 do l[s] = 9 end
                for s = 256, 279 do l[s] = 7 end
                for s = 280, 287 do l[s] = 8 end
                fixedLit = huffman(l, 288)
                local d = {}
                for s = 0, 29 do d[s] = 5 end
                fixedDist = huffman(d, 30)
            end
            codes(fixedLit, fixedDist)
        elseif kind == 2 then
            local nlen, ndist, ncode = bits(5) + 257, bits(5) + 1, bits(4) + 4
            local l = {}
            for i = 0, 18 do l[i] = 0 end
            for i = 1, ncode do l[ORDER[i]] = bits(3) end
            local lencode = huffman(l, 19)
            local lens, i = {}, 0
            while i < nlen + ndist do
                local sym = decode(lencode)
                if sym < 16 then
                    lens[i] = sym
                    i = i + 1
                else
                    local v, rep = 0, 0
                    if sym == 16 then
                        v, rep = lens[i - 1], 3 + bits(2)
                    elseif sym == 17 then
                        rep = 3 + bits(3)
                    else
                        rep = 11 + bits(7)
                    end
                    for _ = 1, rep do
                        lens[i] = v
                        i = i + 1
                    end
                end
            end
            local lit, dist = {}, {}
            for s = 0, nlen - 1 do lit[s] = lens[s] end
            for s = 0, ndist - 1 do dist[s] = lens[nlen + s] end
            codes(huffman(lit, nlen), huffman(dist, ndist))
        else
            error("png: bad deflate block")
        end
    until final == 1
    return out
end

local CHANNELS = { [0] = 1, [2] = 3, [4] = 2, [6] = 4 }

local function paeth(a, b, c)
    local p = a + b - c
    local pa, pb, pc = math.abs(p - a), math.abs(p - b), math.abs(p - c)
    if pa <= pb and pa <= pc then return a end
    if pb <= pc then return b end
    return c
end

local Image = {}
Image.__index = Image

-- r, g, b, a from 0 to 255; x, y from 0 at the top left.
function Image:get(x, y)
    local c, px = self.channels, self.pixels
    local i = (y * self.width + x) * c + 1
    if c == 4 then return px[i], px[i + 1], px[i + 2], px[i + 3] end
    if c == 3 then return px[i], px[i + 1], px[i + 2], 255 end
    if c == 2 then return px[i], px[i], px[i], px[i + 1] end
    return px[i], px[i], px[i], 255
end

function PNG.read(path)
    local f = assert(io.open(path, "rb"))
    local data = f:read("*a")
    f:close()
    assert(data:sub(1, 8) == "\137PNG\r\n\26\n", "png: not a PNG: " .. path)
    local function be(i)
        local a, b, c, d = data:byte(i, i + 3)
        return ((a * 256 + b) * 256 + c) * 256 + d
    end
    local pos, idat = 9, {}
    local w, h, depth, color, interlace
    while pos <= #data do
        local len, kind = be(pos), data:sub(pos + 4, pos + 7)
        local body = pos + 8
        if kind == "IHDR" then
            w, h = be(body), be(body + 4)
            depth, color, interlace = data:byte(body + 8), data:byte(body + 9), data:byte(body + 12)
        elseif kind == "IDAT" then
            idat[#idat + 1] = data:sub(body, body + len - 1)
        elseif kind == "IEND" then
            break
        end
        pos = body + len + 4
    end
    local c = CHANNELS[color]
    assert(depth == 8 and c and interlace == 0, "png: only 8-bit, not interlaced, no palette: " .. path)
    local raw = inflate(table.concat(idat), 3)   -- past the zlib header
    local stride = w * c
    local px = {}
    local at = 1
    for y = 0, h - 1 do
        local filter = raw[at]
        at = at + 1
        local row, up = y * stride, (y - 1) * stride
        for x = 1, stride do
            local v = raw[at]
            at = at + 1
            local a = x > c and px[row + x - c] or 0
            local b = y > 0 and px[up + x] or 0
            local d = (x > c and y > 0) and px[up + x - c] or 0
            if filter == 1 then
                v = v + a
            elseif filter == 2 then
                v = v + b
            elseif filter == 3 then
                v = v + math.floor((a + b) / 2)
            elseif filter == 4 then
                v = v + paeth(a, b, d)
            end
            px[row + x] = v % 256
        end
    end
    return setmetatable({ width = w, height = h, channels = c, pixels = px }, Image)
end

return PNG
