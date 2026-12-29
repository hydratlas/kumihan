# 行の位置を確かめる作り物の原稿と図を書き出す。使い方：make_sample.py 出力フォルダー
import os, struct, sys, zlib
out = sys.argv[1]
os.makedirs(f"{out}/図", exist_ok=True)

def png(name, w, h):                                # 灰色の地に斜めの線を1本引いた図
    rows = b"".join(b"\0" + bytes(60 if x * h // w in (h - y, h - y - 1, h - y + 1) or min(x, y, w - 1 - x, h - 1 - y) < 3 else 225
                                  for x in range(w)) for y in range(h))
    chunk = lambda k, d: struct.pack(">I", len(d)) + k + d + struct.pack(">I", zlib.crc32(k + d))
    open(f"{out}/図/{name}", "wb").write(b"\x89PNG\r\n\x1a\n" + chunk(b"IHDR", struct.pack(">IIBBBBB", w, h, 8, 0, 0, 0, 0))
                                         + chunk(b"IDAT", zlib.compress(rows)) + chunk(b"IEND", b""))
png("横長.png", 600, 370); png("小さい図.png", 300, 129); png("縦長.png", 300, 900)
open(f"{out}/図/配置図.svg", "w").write("""<svg xmlns="http://www.w3.org/2000/svg" viewBox="0 0 400 150" font-family="sans-serif" font-size="28" text-anchor="middle">
<rect x="5" y="5" width="185" height="140" fill="none" stroke="black" stroke-width="2"/><rect x="210" y="5" width="185" height="140" fill="#ddd" stroke="black"/>
<text x="97" y="85">東1ホール</text><text x="302" y="85">南2の直角</text></svg>""")

T = ("基本版面を先に決め、そこへ文字を流し込みます。紙の表と裏、段の左と右で行の位置がそろっているかを測ります。"
     "英単語のtypographyや2026年の数字、{組版|くみはん}のルビ、「かぎ括弧」（丸括弧）も混ぜます。"
     "{紫陽花|あじさい}の{花|はな}が咲き、ちょっと待って、きょうはしゃっくりが止まらなくって、キーボードを打つのもたいへんでした。")
def p(i, n=1):                                      # 長さと始まりを変えて、段の先頭や末尾にいろいろな行を来させる
    r = []
    for k in range(n):
        s = T.split("。")[:-1]; j = (i * 5 + k * 3) % len(s)
        r += ["。".join(s[j:] + s[:j] + s[:(i + k) % 3]) + "。", ""]
    return r

o = ["---", "title: 行の位置の確認", "author: 作り物", "date: 2026年12月29日", "---", "", "# 行の位置の確認", ""]
for i in range(4):
    o += [f"# 大見出し その{i + 1}" + "　柱に入りきらない長い大見出しは途中で切る" * (i % 2 * 3), ""] + p(i, 2)
    o += ["## 中見出し", "### 続けて置いた小見出し"] + p(i + 1)
    o += ["## とても長くて一行では収まらない中見出しを置いたときにも行の位置が変わらないかを確かめるための見出しです"] + p(i + 2)
    o += ["![[横長.png|300]]", ""] + p(i, 2)
    o += ["![[配置図.svg]]", ""] + p(i)
    o += ["![図の説明です。二行になるくらいの長さの説明を付けて、中央に置いた文字の折り返しを見ます](図/小さい図.png)", ""] + p(i + 1)
    o += ["| 項目 | 値 | 備考 |", "|---|---:|---|", "| 判型 | A5 | 仮 |", "| {本文|ほんぶん} | 13級 | " + T[:70] + " |", "| 行送り | 22級 | *圏点*と**太字** |", ""] + p(i + 2)
    o += ["> 引用の段落です。" + T[:90], "> - 引用の中の箇条書き", ""] + p(i)
    o += ["箇条書きが段落のすぐ下に続く書き方です。", "- 一つ目です。" + T[:80], "  - 入れ子の項目です。" + T[60:120], "- 二つ目の{漢字|かん|じ}です。", "- [ ] 済んでいない項目", "- [x] 済んだ項目", ""] + p(i + 1)
    o += ["1. 番号付きの一つ目。", "2. 番号付きの二つ目。" + T[:50], ""] + p(i)
    o += [f"（脚注のある段落です。）[^n{i}]" + T[:60] + "^[その場に書く脚注です。[リンク](https://example.com/)と`コード[`も入ります。]", "", f"[^n{i}]: 脚注の本文です。" + T[:70], ""] + p(i + 1)
    o += ["```bash", "sudo systemctl status example  # {これ|ルビ}にはしない", "journalctl -u example --since today --no-pager --output=short-precise | grep error", "```", ""] + p(i)
    o += ["文中の数式 $\\frac{a}{b}$ と $\\sum_{i=1}^{n} x_i^2$ があっても行は動きません。" + T[:40], "", "$$", "\\sum_{i=1}^{n} \\frac{1}{i^2} < \\frac{\\pi^2}{6}", "$$", ""] + p(i + 2)
    o += ["> [!note] 注記の題", "> 注記の本文です。[[別のノート|別のノートへのリンク]]と[[ノートの名前]]を含みます。", ""] + p(i)
    o += ["Obsidianと同じく、", "Tōkyō、Ōfuna、*Shin’ya no eiga*。改行はそのまま改行になります。==印を付けた文==、~~消した文~~`文中のコード`とhttps://example.com/a/very/long/path_to/some%20page.html?x=1&y=2#zも置きます。%%これは出ません%%", "", "---", ""] + p(i + 1)
o += ["| 番号 | 長い表の行 |", "|---|---|"] + [f"| {n} | {T[n % 40:n % 40 + 12 + n % 30]} |".replace("{", "").replace("}", "").replace("組版|", "").replace("紫陽花|", "").replace("花|", "") for n in range(1, 61)] + [""] + p(0)
o += ["![[縦長.png]]", ""] + p(1, 2)
open(f"{out}/見本.md", "w").write("\n".join(o))
