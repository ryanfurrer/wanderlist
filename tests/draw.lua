-- Draws windows from the layout code into one web page, to look at before the game can be.
-- Sizes, places, colors, text widths and our own pictures are real. The game's art and
-- font aren't here: its boxes and buttons are plain shapes cut to the same rims.
-- Run from the repository root:
--   lua tests/draw.lua page.html form:forever:13:narrowest outlines:minimal:20
-- Each one is window:skin:text size:size (a name from tests/windows.lua; default,
-- narrowest or widest).
local Measured = dofile('tests/measured.lua')
local Windows = Measured.Windows
local OUTPUT = assert(arg[1], 'name the page to write')
assert(arg[2], 'name something to draw, such as form:forever:13')

local function quote(text) return '"' .. tostring(text):gsub('[%c\\"<]', function(c) return string.format('\\u%04x', c:byte()) end) .. '"' end
local function list(values)
    local out = {}
    for index = 1, #values do out[index] = string.format('%.5g', values[index] or 1) end
    return '[' .. table.concat(out, ',') .. ']'
end

local LAYERS = { BACKGROUND = 1, BORDER = 2, ARTWORK = 3, OVERLAY = 4, HIGHLIGHT = 5 }
-- How far in from its control each piece of the game's art starts, and its cut corners
-- (the same measures as tools/make-focus-outlines.py).
local RIMS = {
    { '^common%-search%-border', { 0, 0, 0, 0, 3.5 } }, { '^common%-button%-tertiary', { 3, 1.4, 3, 2.8, 3 } }, { '128%-RedButton', { 1.9, 1.9, 1.9, 1.9, 2.5 } },
}
local pictures = {}

local function textureItem(texture, at, place)
    local atlas = texture.atlas
    if atlas and atlas:find('Frame%-Metal') then return nil end
    for _, rim in ipairs(RIMS) do
        if atlas and atlas:find(rim[1]) then
            local own = texture.parent.rimDrawn
            texture.parent.rimDrawn = true
            return not own and string.format('{rim:%s,red:%s,at:%s', list(rim[2]), tostring(atlas:find('Red') ~= nil), list(place(texture.parent))) or nil
        end
    end
    local name = type(texture.texture) == 'string' and texture.texture:match('Wanderlist[\\/]+Media[\\/]+([%w_]+)')
    if name then
        pictures[name] = true
        local crop = type(texture.texCoord) == 'table' and texture.texCoord or { 0, 1, 0, 1 }
        return string.format('{picture:%s,crop:%s,tint:%s,at:%s', quote(name), list(crop), list(texture.tint or { 1, 1, 1 }), list(at))
    end
    if atlas or texture.texture then return string.format('{art:%s,at:%s', quote(atlas or texture.texture), list(at)) end
    if not texture.color or texture.gradient then return nil end
    local color, tint = { unpack(texture.color) }, texture.tint or { 1, 1, 1 }
    for index = 1, 3 do color[index] = color[index] * tint[index] end
    return string.format('{fill:%s,at:%s', list(color), list(at))
end
local function textItem(text, at, pad)
    local lines = {}
    for index, line in ipairs(Measured.linesIn(text, pad > 0 and math.huge or at[3] - at[1])) do
        lines[index] = string.format('[%s,%.5g]', quote((line[1]:gsub('^MM ', '[] '))), line[2])
    end
    return string.format('{lines:[%s],size:%g,color:%s,justify:%s,top:%s,cut:%s,pad:%d,at:%s', table.concat(lines, ','), Measured.fontSize(text),
        list(text.textColor or { 1, 1, 1 }), quote(text.justifyH or 'LEFT'), tostring(text.justifyV == 'TOP'), tostring(pad == 0), pad, list(at))
end

local function itemsIn(client, frame)
    local place, items = Windows.placer(client.root, frame), {}
    local function visit(object, alpha, clip)
        if not object.shown then return end
        local at, host = place(object), (object.object == 'Texture' or object.object == 'FontString') and object.parent or object
        local function add(order, item, opacity)
            if not item then return end
            items[#items + 1] = { host:GetFrameLevel() * 1000 + order, #items, string.format('%s,alpha:%.4g,clip:%s}', item, math.min(1, opacity), clip and list(clip) or 'null') }
        end
        alpha = alpha * object:GetAlpha()
        local layer = (LAYERS[object.layer] or 3) * 100
        if object.object == 'Texture' then
            add(layer + (object.subLevel or 0) * 2, textureItem(object, at, place), alpha)
        elseif object.object == 'FontString' then
            if object.text ~= '' then add(layer + 50, textItem(object, at, 0), alpha) end
        else
            if object.backdrop then
                add(0, string.format('{fill:%s,edge:%s,at:%s', list(object.background or { 0, 0, 0, 0 }), list(object.backdrop.edgeFile and object.border or {}), list(at)), alpha)
            end
            if object.object == 'ScrollFrame' or object.clipsChildren then
                clip = clip and { math.max(clip[1], at[1]), math.max(clip[2], at[2]), math.min(clip[3], at[3]), math.min(clip[4], at[4]) } or at
            end
            if object.object == 'EditBox' and object.text ~= '' then
                local around = clip
                clip = at
                add(350, textItem(object, at, 8), alpha)
                clip = around
            end
            for _, child in ipairs(object.children) do visit(child, alpha, clip) end
        end
    end
    visit(frame, 1, nil)
    table.sort(items, function(a, b) if a[1] ~= b[1] then return a[1] < b[1] end return a[2] < b[2] end)
    for index, item in ipairs(items) do items[index] = item[3] end
    return items
end

local scenes = {}
for index = 2, #arg do
    local name, skin, size, width = arg[index]:match('^([%w-]+):(%w+):(%d+):?(%w*)$')
    assert(name, arg[index] .. " isn't window:skin:text size:size")
    local window = Windows.named({ name })[1]
    local client = Measured.newClient(skin, tonumber(size))
    local frame = Windows.open(client, window)
    local wanted
    for _, dimensions in ipairs(Measured.sizesOf(frame)) do
        if dimensions[1] == (width ~= '' and width or 'default') then wanted = dimensions end
    end
    assert(wanted, width .. " isn't a size " .. name .. ' has. Windows that resize have narrowest, default and widest; the rest only default')
    Measured.resize(client, frame, wanted)
    Windows.showing(client, window)
    scenes[#scenes + 1] = string.format('{name:%s,width:%g,height:%g,items:[\n%s]}', quote(arg[index]), frame:GetWidth(), frame:GetHeight(), table.concat(itemsIn(client, frame), ',\n'))
end

local hex = {}
for name in pairs(pictures) do
    local file = assert(io.open('Wanderlist/Media/' .. name .. '.tga', 'rb'))
    hex[#hex + 1] = quote(name) .. ':"' .. file:read('*a'):gsub('.', function(c) return string.format('%02x', c:byte()) end) .. '"'
    file:close()
end

local page = assert(io.open(OUTPUT, 'w'))
page:write([=[<!DOCTYPE html><meta charset="utf-8"><title>Drawn from the layout code, not the game</title>
<style>html{background:#201a2c;color:#bbb;font:12px system-ui}body{margin:0;padding:24px;display:flex;flex-wrap:wrap;gap:32px 300px;align-items:flex-start}figure{margin:0}canvas{display:block;margin:-20px -280px -20px -20px}figcaption{margin-bottom:10px}</style>
<script>
const SCENES=[]=], table.concat(scenes, ',\n'), '];\nconst PICTURES={', table.concat(hex, ','), '};\nconst LINE=', Measured.line, [=[;
const AROUND=20,CARD=280,SCALE=2;
function decode(hex){
  const b=Uint8Array.from(hex.match(/../g),v=>parseInt(v,16)),w=b[12]+b[13]*256,h=b[14]+b[15]*256,data=new ImageData(w,h),down=b[17]&32;
  for(let y=0;y<h;y++)for(let x=0;x<w;x++){const from=18+b[0]+((down?y:h-1-y)*w+x)*4,to=(y*w+x)*4;data.data.set([b[from+2],b[from+1],b[from],b[from+3]],to)}
  const c=document.createElement('canvas');c.width=w;c.height=h;c.getContext('2d').putImageData(data,0,0);return c}
const images=Object.fromEntries(Object.entries(PICTURES).map(([k,v])=>[k,decode(v)]));
const css=c=>`rgba(${c.slice(0,3).map(v=>Math.round(v*255))},${c[3]??1})`;
function tinted(image,tint){
  const c=document.createElement('canvas');c.width=image.width;c.height=image.height;const x=c.getContext('2d');
  x.drawImage(image,0,0);x.globalCompositeOperation='multiply';x.fillStyle=css(tint.slice(0,3));x.fillRect(0,0,c.width,c.height);
  x.globalCompositeOperation='destination-in';x.drawImage(image,0,0);return c}
function drawText(x,o,l,t,w,h){
  x.font=o.size+'px Georgia,serif';x.textBaseline='alphabetic';x.fillStyle=css(o.color);
  const top=o.top?t:t+(h-o.lines.length*o.size*LINE)/2;
  o.lines.forEach(([words,size],n)=>{
    if(o.cut&&size>w+1){const whole=size,letters=words.length;while(words&&size>w){words=words.slice(0,-1);size=whole*(words.length+1.5)/letters}words+='...'}
    const left=o.justify=='CENTER'?l+(w-size)/2:o.justify=='RIGHT'?l+w-size:l+o.pad;
    x.save();x.translate(left,top+(n*LINE+.965)*o.size);x.scale(size/Math.max(1,x.measureText(words).width),1);x.fillText(words,0,0);x.restore()})}
function draw(x,o){
  const[l,t,r,b]=o.at,w=r-l,h=b-t;if(w<=0||h<=0)return;
  x.globalAlpha=o.alpha;if(o.clip){x.beginPath();x.rect(o.clip[0],o.clip[1],o.clip[2]-o.clip[0],o.clip[3]-o.clip[1]);x.clip()}
  if(o.lines)return drawText(x,o,l,t,w,h);
  if(o.picture){const i=tinted(images[o.picture],o.tint),[a,c,d,e]=o.crop;return x.drawImage(i,a*i.width,d*i.height,(c-a)*i.width,(e-d)*i.height,l,t,w,h)}
  if(o.rim){const[a,c,d,e,k]=o.rim,L=l+a,T=t+c,R=r-d,B=b-e;x.beginPath();x.moveTo(L+k,T);x.lineTo(R-k,T);x.lineTo(R,T+k);x.lineTo(R,B-k);x.lineTo(R-k,B);x.lineTo(L+k,B);x.lineTo(L,B-k);x.lineTo(L,T+k);x.closePath();
    x.fillStyle=o.red?'#6b1512':'#15120f';x.fill();x.strokeStyle='#8a7a5c';x.lineWidth=1;return x.stroke()}
  if(o.art){x.strokeStyle='rgba(200,180,130,.35)';x.lineWidth=.5;return x.strokeRect(l+.25,t+.25,w-.5,h-.5)}
  x.fillStyle=css(o.fill);x.fillRect(l,t,w,h);if(o.edge?.length){x.strokeStyle=css(o.edge);x.lineWidth=1;x.strokeRect(l+.5,t+.5,w-1,h-1)}}
addEventListener('DOMContentLoaded',()=>{for(const s of SCENES){
  const figure=document.body.appendChild(document.createElement('figure')),c=document.createElement('canvas');
  figure.innerHTML='<figcaption></figcaption>';figure.firstChild.textContent=s.name;figure.append(c);
  const w=s.width+AROUND+CARD,h=s.height+AROUND*2;c.width=w*SCALE;c.height=h*SCALE;c.style.width=w+'px';c.style.height=h+'px';
  const x=c.getContext('2d');x.scale(SCALE,SCALE);x.translate(AROUND,AROUND);x.fillStyle='#1b1714';x.fillRect(0,0,s.width,s.height);x.strokeStyle='#8a7a5c';x.strokeRect(0,0,s.width,s.height);
  for(const o of s.items){x.save();draw(x,o);x.restore()}}});
</script>
]=])
page:close()
print('Drew ' .. #scenes .. ' in ' .. OUTPUT)
