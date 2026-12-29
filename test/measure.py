# PDFの行の位置を測り、基本版面の行から外れた行と、重なった字を数える。使い方：measure.py ファイル.pdf...
# 版面の行の位置は文書全体で1つ。ページの表裏と段の左右がそろっていなければ、必ず外れとして出る。
import collections, subprocess, sys
import xml.etree.ElementTree as ET
MM = 72 / 25.4
PITCH = 5.5 * MM                                     # 行送り22級
SIZES = {"本文": 3.25 * MM, "表と図の説明": 2.75 * MM, "コード": 8.0}
LIMIT = 0.1                                          # 許すずれ（ポイント。約0.035mm）
failed = False
for name in sys.argv[1:]:
    xml = subprocess.run(["mutool", "draw", "-q", "-F", "stext", name], capture_output=True, check=True).stdout
    pages, lines = ET.fromstring(xml).findall("page"), []
    overlap = []
    for no, page in enumerate(pages, 1):
        rows, seen = collections.defaultdict(str), collections.defaultdict(list)
        for font in page.iter("font"):
            kind = next((k for k, z in SIZES.items() if abs(float(font.get("size")) - z) < .12), None)
            if float(font.get("size")) > 7:                                  # ルビより大きい和文の字どうしの重なり
                for c in font.iter("char"):
                    x, y, z = float(c.get("x")), float(c.get("y")), float(font.get("size"))
                    if not "ぁ" <= c.get("c") <= "\u9fff": continue       # 約物と欧文は詰まるのが正しいので除く
                    near = [d for i in (-1, 0, 1) for j in (-1, 0, 1) for d in seen[int(x // 20) + i, int(y // 20) + j]]
                    if any(abs(x - u) < .5 * z and abs(y - v) < .7 * z for u, v in near): overlap.append((no, c.get("c")))
                    seen[int(x // 20), int(y // 20)].append((x, y))
            # 数式の字は、本文と同じ大きさでも上下するので数えない
            if not kind or "Math" in font.get("name") or font.get("name")[:2] == "LM": continue
            for c in font.iter("char"):
                if c.get("c").strip():
                    rows[kind, int(float(c.get("x")) > float(page.get("width")) / 2), round(float(c.get("y")), 2)] += c.get("c")
        lines += [(no, *key, text) for key, text in rows.items()]
    body = sorted(y % PITCH for _, k, _, y, _ in lines if k == "本文")
    if not body: sys.exit(f"{name}：本文の行が見つかりません")
    ref = collections.Counter(round(y, 2) for y in body).most_common(1)[0][0]
    off = lambda y: min((y - ref) % PITCH, (ref - y) % PITCH)
    total, bad = collections.Counter(k for _, k, *_ in lines), [l for l in lines if off(l[3]) > LIMIT]
    wrong = collections.Counter(k for _, k, *_ in bad)
    print(f"{name.split('/')[-1]}：{len(pages)}ページ　" + "　".join(f"{k} {wrong[k]}/{n}行" for k, n in total.items()) + f"　重なった字 {len(overlap)}　（外れ/全体）")
    if overlap: print("  重なり：" + "".join(c for _, c in overlap[:30]) + f"（{overlap[0][0]}ページから）")
    for no, k, col, y, t in bad[:12]: print(f"  {no}ページ{'左右'[col]} {k} {off(y):.2f}pt「{t[:24]}」")
    failed |= bool(bad or overlap)
sys.exit(failed)
