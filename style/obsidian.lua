-- ObsidianのMarkdownを読み、kumihan.sty の命令に置き換える（pandocのカスタムリーダー）。
-- 使い方：pandoc -f obsidian.lua --template template.latex -t latex 原稿.md

---- 版面の表。字数と行数を変えるときはここだけを直す ----
-- 本文は13級（3.25mm）、行送りは22級（5.5mm）で共通
local PAGES = {
  A5 = { size = "a5", [1] = {34, 30}, [2] = {18, 32} },
  B5 = { size = "b5", [1] = {40, 38}, [2] = {22, 40} },  -- JISのB5
  A4 = { size = "a4", [1] = {44, 46}, [2] = {25, 46} },
}
local CALLOUT = { note="メモ", info="情報", tip="ヒント", important="重要", warning="注意", caution="注意",
  todo="やること", question="問い", example="例", quote="引用", abstract="要約", summary="要約",
  success="完了", failure="失敗", danger="危険", bug="不具合" }

local FORMAT_IN = "commonmark_x-smart-subscript-superscript-attributes-emoji-definition_lists-fenced_divs"
  .. "-bracketed_spans-alerts-fancy_lists+tex_math_dollars+wikilinks_title_after_pipe+hard_line_breaks+autolink_bare_uris"

-- 私用領域の文字を、変換の途中だけの目印に使う
local R1, R2, R3, R4 = "\u{E001}", "\u{E002}", "\u{E003}", "\u{E004}"
local VAULT, SRCDIR = os.getenv("KUMIHAN_VAULT") or ".", os.getenv("KUMIHAN_SRCDIR") or "."
local WORK = os.getenv("KUMIHAN_WORK") or "."
local function quote(s) return "'" .. s:gsub("'", "'\\''") .. "'" end
local function warn(s) io.stderr:write("注意：" .. s .. "\n") end
local function tex(s) return pandoc.RawInline("latex", s) end
local function texblock(s) return pandoc.RawBlock("latex", s) end
local SPECIAL = { ["\\"]="\\textbackslash{}", ["~"]="\\textasciitilde{}", ["^"]="\\textasciicircum{}" }
local function esc(s) return (s:gsub("[\\~^#%%&_{}$]", function(c) return SPECIAL[c] or "\\" .. c end)) end
local function latex(blocks_or_inlines)
  local t = pandoc.utils.type(blocks_or_inlines)
  local doc = pandoc.Pandoc(t == "Inlines" and { pandoc.Plain(blocks_or_inlines) } or blocks_or_inlines)
  return (pandoc.write(doc, "latex", { wrap_text = "none" }):gsub("%s+$", ""))
end

---- 1. 読む前に、Obsidianだけの書き方を直す（コードの中は触らない） ----
local notes
local function prepare_text(s)
  s = s:gsub("%%%%.-%%%%", "")
  -- ルビ：{漢字|かんじ}、1字ずつなら{漢字|かん|じ}。表の中の \| も可
  s = s:gsub("{([^{}|\\\n]+)\\?|([^{}\n]+)}", function(b, r) return R1 .. b .. R2 .. r:gsub("\\?|", R3) .. R1 end)
  s = s:gsub("==([^=\n]+)==", "<mark>%1</mark>")
  s = s:gsub("!%[%[([^%]\n]+)%]%]", function(x)
    local f, opt = x:match("^([^|]*[^|\\])\\?|(.*)$")
    return "![" .. (opt or "") .. "](<" .. (f or x):gsub("#.*$", "") .. "> \"obsidian\")"
  end)
  s = s:gsub("%^(%b[])", function(n)                 -- 脚注の中の[リンク](先)の括弧も対応を見る
    if n:find("\n%s*\n") then return nil end
    notes[#notes + 1] = n:sub(2, -2)
    return "[^kumihan" .. #notes .. "]"
  end)
  return s
end
local function prepare(src)
  notes = {}
  local out, fence, text, codes = {}, nil, {}, {}
  local function flush()
    if #text == 0 then return end
    local s, r, pos = table.concat(text, "\n"), {}, 1
    while true do                                   -- 文中の `コード` は番号に置き換え、最後に戻す
      local a, b = s:find("`+", pos)
      if not a then break end
      local ticks = s:sub(a, b)
      local c, d = s:find("%f[`]" .. ticks .. "%f[^`]", b + 1)
      r[#r + 1] = s:sub(pos, a - 1)
      if c then codes[#codes + 1] = s:sub(a, d); r[#r + 1] = R4 .. #codes .. R4; pos = d + 1
      else r[#r + 1] = ticks; pos = b + 1 end
    end
    r[#r + 1] = s:sub(pos)
    out[#out + 1] = prepare_text(table.concat(r)); text = {}
  end
  local front = src:match("^%-%-%-\n.-\n%-%-%-\n") or ""
  for line in (src:sub(#front + 1) .. "\n"):gmatch("(.-)\r?\n") do
    local mark = line:match("^[%s>]*(```+)") or line:match("^[%s>]*(~~~+)")
    if fence then
      out[#out + 1] = line
      if mark and mark:sub(1, #fence) == fence then fence = nil end
    elseif mark then flush(); fence = mark; out[#out + 1] = line
    else text[#text + 1] = (line:gsub("%s+%^[%w%-]+$", "")) end
  end
  flush()
  for i, n in ipairs(notes) do out[#out + 1] = "\n[^kumihan" .. i .. "]: " .. n end
  local body = table.concat(out, "\n"):gsub(R4 .. "(%d+)" .. R4, function(i) return codes[tonumber(i)] end)
  return front .. body .. "\n"
end

---- 2. 文の中 ----
local function plain(x)                              -- ルビの読みを除いた文字だけ
  return (pandoc.utils.stringify(x):gsub(R2 .. ".-" .. R1, ""):gsub(R1, ""))
end
local function has_wide(s)                           -- 和文の字を含むか
  for _, c in utf8.codes(s) do if c >= 0x3000 then return true end end
  return false
end
local function ruby(base, yomi)
  local parts = {}
  for p in (yomi .. R3):gmatch("(.-)" .. R3) do parts[#parts + 1] = esc(p) end
  local chars = {}
  for _, c in utf8.codes(base) do chars[#chars + 1] = esc(utf8.char(c)) end
  if #parts > 1 and #parts == #chars then
    return "\\ltjruby{" .. table.concat(chars, "|") .. "}{" .. table.concat(parts, "|") .. "}"
  end
  if #parts > 1 then warn("ルビの区切りの数が字数と違います：" .. base) end
  return "\\ltjruby{" .. esc(base) .. "}{" .. table.concat(parts) .. "}"
end
local function Str(el)
  if not el.text:find(R1, 1, true) then return nil end
  local out, s, pos = pandoc.List(), el.text, 1
  while true do
    local a, b, base, yomi = s:find(R1 .. "(.-)" .. R2 .. "(.-)" .. R1, pos)
    if not a then break end
    if a > pos then out:insert(pandoc.Str(s:sub(pos, a - 1))) end
    out:insert(tex(ruby(base, yomi))); pos = b + 1
  end
  if pos <= #s then out:insert(pandoc.Str(s:sub(pos))) end
  return out
end
-- 和文に続けて書いたURLも、途中で折り返せるリンクにする
local function split_urls(el)
  local a, b = el.text:find("https?://[!-~]+")
  if not a then return nil end
  while el.text:sub(b, b):find("[.,;:!?)]") do b = b - 1 end
  local url, out = el.text:sub(a, b), pandoc.List()
  if a > 1 then out:insert(pandoc.Str(el.text:sub(1, a - 1))) end
  out:insert(pandoc.Link({ pandoc.Str(url) }, url, "", { class = "uri" }))
  if b < #el.text then
    local rest = pandoc.Str(el.text:sub(b + 1)); out:extend(split_urls(rest) or { rest })
  end
  return out
end
-- *和文* は圏点、*Latin* はイタリック
local function Emph(el)
  local s = pandoc.utils.stringify(el)
  if not has_wide(s) then return nil end
  for _, x in ipairs(el.content) do
    if x.t ~= "Str" and x.t ~= "Space" then return pandoc.Strong(el.content) end
  end
  return tex("\\ltjkenten{" .. esc(s) .. "}")
end
local function keep_note_marks(inlines)              -- 句点や括弧のすぐ後の注の番号を、行の頭に出さない
  for i = #inlines, 2, -1 do
    local s = inlines[i].t == "Note" and inlines[i - 1].t == "Str" and inlines[i - 1].text or ""
    local last = s:match("[\xE3\xEF][\x80-\xBF][\x80-\xBF]$")
    if last and ("、。，．）」』】〉》〕］｝"):find(last, 1, true) then
      inlines[i - 1] = pandoc.Str(s:sub(1, -4)); inlines:insert(i, tex("\\kumikeep{" .. last .. "}"))
    end
  end
  return inlines
end
local function Code(el)
  return tex("\\kumicode{" .. esc(el.text) .. "}")
end
local function Link(el)
  if el.classes:includes("wikilink") or not el.target:find("^%a[%w+.-]*:") then return el.content end
  return tex(latex(pandoc.Inlines { el }))           -- 先に固めて、下のURLの処理が中に入らないようにする
end
local function Strikeout(el)
  warn("取り消し線の文は載せません：" .. pandoc.utils.stringify(el))
  return {}
end
-- ==印== は太字と同じくゴシックにする
local function RawInline(el)
  if el.format ~= "html" then return nil end
  local t = el.text:lower()
  if t:find("^<br") then return pandoc.LineBreak() end
  if t == "<mark>" then return tex("\\textbf{") elseif t == "</mark>" then return tex("}") end
end

---- 3. 図 ----
local index, svgs = nil, 0
local function exists(p) local f = io.open(p, "rb"); if f then f:close() return true end end
local function find_image(src)
  src = src:gsub("%%(%x%x)", function(h) return string.char(tonumber(h, 16)) end)
  for _, p in ipairs { SRCDIR .. "/" .. src, VAULT .. "/" .. src } do if exists(p) then return p end end
  if not index then                                 -- Obsidianと同じく、保管庫全体から名前で探す
    index = {}
    local h = io.popen("find " .. quote(VAULT) .. " -name '.*' -prune -o -type f -print")
    for p in h:lines() do local n = p:match("[^/]+$"); index[n] = index[n] or p end
    h:close()
  end
  return index[src:match("[^/]+$")]
end
local function svg_to_pdf(path)                      -- 線と文字のまま、大きさも変えずにPDFにする
  local h = io.open(path, "rb"); local src = h:read("a"); h:close()
  if src:find("<foreignObject", 1, true) then warn("SVGの中のHTMLの文字（foreignObject）は出ません：" .. path) end
  svgs = svgs + 1
  local out = WORK .. "/svg" .. svgs .. ".pdf"
  if not os.execute("rsvg-convert -f pdf -o " .. quote(out) .. " " .. quote(path)) then
    error("SVGの図を読めません：" .. path, 0)
  end
  return out
end
local function figure(img, caption)
  local label = pandoc.utils.stringify(img.caption)
  local text = label:match("^(.-)|?%d+$") or label:match("^(.-)|?%d+x%d+$")
  local px = tonumber(label:match("(%d+)$") and (label:match("(%d+)x%d+$") or label:match("(%d+)$")))
  local sized = px and (label:match("^%d+x?%d*$") or label:match("|%d+x?%d*$"))
  if sized then caption = text ~= "" and pandoc.Inlines(text) or pandoc.Inlines {} 
  elseif img.title == "obsidian" then caption = pandoc.Inlines(label) end
  local ext = (img.src:match("%.(%w+)$") or ""):lower()
  if not ({ png = 1, jpg = 1, jpeg = 1, pdf = 1, svg = 1 })[ext] then
    error("この形式の図は使えません（png、jpg、pdf、svgだけ）：" .. img.src, 0)
  end
  local path = find_image(img.src)
  if not path then error("図が見つかりません：" .. img.src, 0) end
  if ext == "svg" then path = svg_to_pdf(path) end
  local opt = sized and string.format("width=%.2fmm", px * 25.4 / 96) or ""
  return texblock("\\kumifigure{\\detokenize{" .. path .. "}}{" .. opt .. "}{" .. latex(caption) .. "}")
end

---- 4. 段落、表、数式、コード、引用 ----
local ALIGN = { AlignRight = "r", AlignCenter = "c" }
local function display_math(s)
  s = s:gsub("^%s+", ""):gsub("%s+$", ""):gsub("\n%s*\n", "\n")
  s = s:gsub("{align%*?}", "{aligned}"):gsub("{gather%*?}", "{gathered}")
  return texblock("\\begin{gridblock}\\centering$\\displaystyle " .. s .. "$\\end{gridblock}")
end
-- 図と別行立ての数式は、段落の途中にあってもそこで段落を分ける
local function Para(el)
  local out, cur = pandoc.List(), pandoc.Inlines {}
  local function flush()
    while #cur > 0 and (cur[1].t == "LineBreak" or cur[1].t == "SoftBreak" or cur[1].t == "Space") do cur:remove(1) end
    while #cur > 0 and (cur[#cur].t == "LineBreak" or cur[#cur].t == "SoftBreak" or cur[#cur].t == "Space") do cur:remove() end
    if #cur > 0 then out:insert(pandoc.Para(cur)); cur = pandoc.Inlines {} end
  end
  for _, x in ipairs(el.content) do
    if x.t == "Image" then flush(); out:insert(figure(x, x.caption))
    elseif x.t == "Math" and x.mathtype == "DisplayMath" then flush(); out:insert(display_math(x.text))
    else cur:insert(x) end
  end
  if #out > 0 then flush(); return out end
end
local function width_of(s)                           -- 全角を1、半角を0.5として数える
  local w = 0
  for _, c in utf8.codes(s) do w = w + ((c < 0x2000) and 0.55 or 1) end
  return w
end
local LINE
local function Table(el)
  local t, n = pandoc.utils.to_simple_table(el), 0
  local rows = { t.headers }
  for _, r in ipairs(t.rows) do rows[#rows + 1] = r end
  n = #t.headers
  -- 字は11級。本文の1行（13級でLINE字）に入る字数から、列の間（1字ずつ）を引いた残りを配る
  local room = LINE * 13 / 11 - (n - 1) - 0.2
  local natural, least, total, sum = {}, {}, 0, 0
  for c = 1, n do
    natural[c], least[c] = 1, 1
    for i, r in ipairs(rows) do                      -- 短い語（見出しは4字、中身は6字まで）は途中で割らない
      local w = width_of(plain(r[c] or {})) + 0.3
      natural[c] = math.max(natural[c], w)
      if w <= (i == 1 and 4.4 or 6.4) then least[c] = math.max(least[c], w) end
    end
    total = total + natural[c]; sum = sum + least[c]
  end
  if total > room then                               -- 割らない幅を先に取り、残りを足りない分に応じて配る
    for c = 1, n do
      natural[c] = sum < room and least[c] + (room - sum) * (natural[c] - least[c]) / (total - sum)
        or room * least[c] / sum
    end
  end
  local has_head = pandoc.utils.stringify(pandoc.Blocks(pandoc.List(t.headers):map(function(b) return pandoc.Div(b) end))) ~= ""
  local out = { "\\begin{kumitable}" }
  for i = has_head and 1 or 2, #rows do
    local cells = {}
    for c = 1, n do
      cells[c] = string.format("\\kumicell{%.2fmm}{%s}{%s}", natural[c] * 2.75,
        ALIGN[tostring(t.aligns[c])] or "l", latex(pandoc.Blocks(rows[i][c] or {})))
    end
    local top, head = (i == 1) or (i == 2 and not has_head), i == 1
    out[#out + 1] = (top and "\\kumi@toptrue" or "\\kumi@topfalse") .. ((head or i == #rows) and "\\kumi@bottomtrue" or "\\kumi@bottomfalse")
      .. "\\kumirow{" .. table.concat(cells) .. "}" .. (head and "\\nobreak" or "")
  end
  out[#out + 1] = "\\end{kumitable}"
  if #t.caption > 0 then warn("表の説明は組みません") end
  return texblock("\\makeatletter\n" .. table.concat(out, "\n") .. "\n\\makeatother")
end
local function CodeBlock(el)
  local out = { "\\begin{kumiverb}" }
  for line in (el.text .. "\n"):gmatch("(.-)\n") do
    local indent, rest = line:gsub("\t", "    "):match("^( *)(.*)$")
    rest = esc(rest):gsub("([-/=,|.:;)])", "%1\\allowbreak{}"):gsub(" ", "\\ ")
    out[#out + 1] = "\\kumiverbline{" .. ("~"):rep(#indent) .. rest .. "}"
  end
  out[#out + 1] = "\\end{kumiverb}"
  return texblock(table.concat(out, "\n"))
end
local function BlockQuote(el)                        -- > [!note] 題
  local f = el.content[1]
  local kind = f and f.t == "Para" and f.content[1] and f.content[1].t == "Str" and f.content[1].text:match("^%[!(%a+)%][+-]?$")
  if not kind then return nil end
  local title, body, seen = pandoc.Inlines {}, pandoc.Inlines {}, false
  for i = 2, #f.content do
    local x = f.content[i]
    if not seen and (x.t == "LineBreak" or x.t == "SoftBreak") then seen = true
    elseif seen then body:insert(x) elseif #title > 0 or x.t ~= "Space" then title:insert(x) end
  end
  if #title == 0 then title = pandoc.Inlines(CALLOUT[kind:lower()] or kind) end
  local blocks = pandoc.Blocks { texblock("\\kumicallout{" .. latex(title) .. "}") }
  if #body > 0 then blocks:insert(pandoc.Para(body)) end
  for i = 2, #el.content do blocks:insert(el.content[i]) end
  return pandoc.BlockQuote(blocks)
end
local function HorizontalRule() return texblock("\\kumibreak") end

---- 5. まとめ ----
local function options(meta)
  local function get(k) return meta[k] and pandoc.utils.stringify(meta[k]) end
  local paper, cols = (os.getenv("KUMIHAN_PAPER") or get("判型") or "A5"):upper(), tonumber(os.getenv("KUMIHAN_COLUMNS") or get("段組") or 1)
  local p = PAGES[paper]
  if not p or not p[cols] then error("判型はA5、B5、A4、段組は1か2です", 0) end
  LINE = p[cols][1]
  local o = string.format("paper=%s,jafontsize=13Q,fontsize=13Q,baselineskip=22Q,line_length=%dzw,number_of_lines=%d", p.size, LINE, p[cols][2])
  if cols == 2 then o = o .. ",twocolumn,column_gap=2zw" end
  return o
end
-- 表題。titleがなく、大見出しが先頭の1つだけなら、それを表題にする。表題と同じ先頭の大見出しは繰り返さない
local function set_title(blocks, meta)
  local h, count = blocks[1], 0
  for _, b in ipairs(blocks) do if b.t == "Header" and b.level == 1 then count = count + 1 end end
  local first = h and h.t == "Header" and h.level == 1
  local alone = first and count == 1 and not meta.title
  if not meta.title then meta.title = pandoc.MetaInlines(pandoc.Inlines(os.getenv("KUMIHAN_NAME") or "")) end
  if alone or first and plain(h):gsub("%s", "") == plain(meta.title):gsub("%s", "") then
    meta.title = pandoc.MetaInlines(h.content); blocks:remove(1); count = count - 1
  end
  local pdftitle = pandoc.MetaInlines { tex(esc(plain(meta.title))) }
  for i, x in ipairs(meta.title) do                  -- 長い表題を「：」の後で改行できるようにする
    local a, b = (x.text or ""):match("^(.-：)(.+)$")
    if a then
      local t = pandoc.List(meta.title); t[i] = pandoc.Str(b)
      t:insert(i, tex("\\kumisub{}")); t:insert(i, pandoc.Str(a))
      meta.title = pandoc.MetaInlines(t); break
    end
  end
  -- 大見出しがない文書では、右のページの柱に中見出しを出す
  if count == 0 then blocks:insert(1, texblock("\\renewcommand{\\subsectionmark}[1]{\\markright{#1}}")) end
  return pdftitle
end
local function read(input)
  local doc = pandoc.read(prepare(tostring(input)), FORMAT_IN)
  local meta = doc.meta
  local opt = options(meta)
  meta.pdftitle = set_title(doc.blocks, meta)
  meta.classoptions = pandoc.MetaInlines { tex(opt) }
  doc = pandoc.Pandoc(doc.blocks, meta)
  doc = doc:walk { Str = Str, Code = Code, Link = Link, RawInline = RawInline }:walk { Str = split_urls }
  doc = doc:walk { Emph = Emph, Strikeout = Strikeout, BlockQuote = BlockQuote, CodeBlock = CodeBlock, HorizontalRule = HorizontalRule }
  return doc:walk { Inlines = keep_note_marks }:walk { Para = Para, Table = Table }
end
-- 原稿の誤りは、プログラムの行番号を出さずに理由だけを伝える
function Reader(input)
  local ok, doc = pcall(read, input)
  if ok then return doc end
  io.stderr:write(tostring(doc):gsub("^Error running Lua:%s*", ""):gsub("\nstack traceback:.*$", "") .. "\n")
  os.exit(1)
end
