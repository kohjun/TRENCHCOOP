"""Draw Earth Mart's package artwork from vector-like primitives.

Run python tools/build_grocery_prints.py from any directory (Pillow and
the bundled Jua font). No downloaded art, network or editor needed.
The ordered model/edition IDs are also save identifiers. Append, never sort.
"""
from __future__ import annotations

import json
import math
import sys
from pathlib import Path

from PIL import Image, ImageDraw, ImageFont

ROOT = Path(__file__).resolve().parents[1]
LABELS = ROOT / "assets" / "labels"
FONT = str(ROOT / "assets" / "fonts" / "Jua-Regular.ttf")
# Four editions per line. Hue pairs are the shell and seal inks, followed
# by the pictogram, front-of-pack flavor, Korean and English product names.
LINES = [
    ("carton", "Moolu", [
        ("4F9EE5", "3C499B", "milk", "PURE MILK", "목장 흰우유", "Meadow Milk"),
        ("EF93AC", "903D78", "berry", "BERRY MILK", "딸기 우유", "Strawberry Milk"),
        ("FFCF5B", "EB8235", "banana", "BANANA MILK", "바나나 우유", "Banana Milk"),
        ("E4A450", "56304A", "choco", "CHOCO MILK", "초코 우유", "Chocolate Milk"),
    ]),
    ("cup", "Yoobi", [
        ("75DACC", "346AA5", "milk", "NATURAL", "플레인 요구르트", "Plain Yogurt"),
        ("8D9DDF", "4F4F9A", "blue", "BLUEBERRY", "블루베리 요구르트", "Blueberry Yogurt"),
        ("FD9778", "D94656", "peach", "PEACH", "백도 요구르트", "White Peach Yogurt"),
        ("FA7486", "B70C48", "cherry", "CHERRY", "체리 요구르트", "Cherry Yogurt"),
    ]),
    ("tub", "Snoopa", [
        ("64DFCC", "492B55", "mint", "MINT CHIP", "민트칩 아이스크림", "Mint Chip Ice Cream"),
        ("FF978B", "C85460", "berry", "BERRY SWIRL", "딸기 아이스크림", "Berry Swirl Ice Cream"),
        ("FFBE79", "D96E50", "vanilla", "VANILLA", "바닐라 아이스크림", "Vanilla Ice Cream"),
        ("69CCE7", "392B58", "cookie", "COOKIES", "쿠키 아이스크림", "Cookie Ice Cream"),
    ]),
    ("cheese", "Gouzi", [
        ("FFAD38", "E44B26", "cheese", "CHEDDAR", "체다 치즈", "Mild Cheddar"),
        ("FFE16F", "3E88B8", "milk", "MOZZARELLA", "모차렐라 치즈", "Soft Mozzarella"),
        ("FF982F", "BE4533", "chilli", "PEPPER", "고추 치즈", "Pepper Jack"),
        ("F3D66A", "369960", "mint", "HERB", "허브 치즈", "Garden Herb Cheese"),
    ]),
    ("pudding", "Wobbi", [
        ("FCB354", "A44332", "honey", "CARAMEL", "캐러멜 푸딩", "Caramel Flan"),
        ("E69962", "622F4C", "choco", "COCOA", "코코아 푸딩", "Cocoa Custard"),
        ("FAA4C0", "A34C75", "berry", "BERRY", "딸기 푸딩", "Pink Berry Pudding"),
        ("B7D899", "477967", "mint", "MATCHA", "말차 푸딩", "Matcha Pudding"),
    ]),
    ("butter", "Delli", [
        ("FFDC59", "2668A4", "salt", "SEA SALT", "소금 버터", "Sea Salt Butter"),
        ("FFE878", "E45D42", "milk", "UNSALTED", "무염 버터", "Sweet Cream Butter"),
        ("F1E563", "CD7F34", "honey", "HONEY", "꿀 버터", "Honey Butter"),
        ("BED450", "63823B", "garlic", "GARLIC", "마늘 버터", "Garlic Butter"),
    ]),
    ("bag", "Krunzi", [
        ("FAA328", "D54D22", "potato", "ORIGINAL", "오리지널 감자칩", "Classic Potato Chips"),
        ("F58527", "A53136", "cheese", "CHEDDAR", "치즈 감자칩", "Cheddar Chips"),
        ("D83443", "72203D", "chilli", "HOT CHILLI", "매운 감자칩", "Chilli Chips"),
        ("268D90", "432D60", "onion", "ONION", "양파 감자칩", "Onion Chips"),
    ]),
    ("cereal", "Oopli", [
        ("2789C0", "343987", "honey", "HONEY O'S", "허니링 시리얼", "Honey Loops"),
        ("D767B1", "863965", "berry", "BERRY O'S", "딸기링 시리얼", "Berry Loops"),
        ("98566B", "44346A", "choco", "COCO O'S", "초코링 시리얼", "Cocoa Loops"),
        ("9F74C6", "353480", "blue", "BLUE O'S", "블루링 시리얼", "Blueberry Loops"),
    ]),
    ("tin", "Crimby", [
        ("E36C5E", "852B51", "cookie", "CHOC CHIP", "초코칩 쿠키", "Choc Chip Cookies"),
        ("196B9C", "F2B44B", "butter", "BUTTER", "버터 쿠키", "Butter Cookies"),
        ("E2875B", "1E646A", "almond", "ALMOND", "아몬드 쿠키", "Almond Cookies"),
        ("429495", "E39339", "honey", "OAT HONEY", "꿀 오트 쿠키", "Honey Oat Cookies"),
    ]),
    ("pouch", "Blippo", [
        ("E8497B", "8E1946", "berry", "BERRY POP", "딸기 젤리", "Berry Gummies"),
        ("EAC924", "C54B32", "lemon", "SOUR LEMON", "레몬 젤리", "Lemon Gummies"),
        ("A448AF", "682865", "grape", "GRAPE BURST", "포도 젤리", "Grape Gummies"),
        ("ACCA33", "1E806A", "apple", "GREEN APPLE", "풋사과 젤리", "Green Apple Gummies"),
    ]),
    ("noodles", "Zuppo", [
        ("EA4042", "6E293C", "chilli", "RED HOT", "불꽃 라면", "Red Hot Noodles"),
        ("F06637", "BD3441", "shrimp", "SHRIMP", "새우 라면", "Shrimp Noodles"),
        ("FFC04F", "914039", "cheese", "CHEESE", "치즈 라면", "Cheese Noodles"),
        ("63C3A0", "27607A", "mushroom", "MUSHROOM", "버섯 라면", "Mushroom Noodles"),
    ]),
    ("bar", "Tobbo", [
        ("813D3B", "DA975D", "choco", "DARK 72", "다크 초콜릿", "Dark Chocolate"),
        ("5286CD", "34305C", "milk", "MILK", "밀크 초콜릿", "Milk Chocolate"),
        ("AB4940", "782838", "almond", "NUT CRUNCH", "아몬드 초콜릿", "Almond Chocolate"),
        ("6D5093", "38345F", "cookie", "COOKIE", "쿠키 초콜릿", "Cookie Chocolate"),
    ]),
    ("soda", "Fizzyo", [
        ("E73A47", "682042", "cherry", "CHERRY", "체리 소다", "Cherry Soda"),
        ("36C18A", "126886", "lime", "LIME", "라임 소다", "Lime Soda"),
        ("2C99D0", "235589", "blue", "BLUE RUSH", "블루베리 소다", "Blueberry Soda"),
        ("F86332", "CD3736", "orange", "ORANGE", "오렌지 소다", "Orange Soda"),
    ]),
    ("bottle", "Pulpzi", [
        ("F79235", "3E9458", "orange", "ORANGE", "오렌지 주스", "Orange Juice"),
        ("BFD951", "468146", "apple", "APPLE", "풋사과 주스", "Green Apple Juice"),
        ("FFA93C", "C6543D", "mango", "MANGO", "망고 주스", "Mango Juice"),
        ("F59681", "639145", "peach", "PEACH", "복숭아 주스", "Peach Juice"),
    ]),
    ("jar", "Jamby", [
        ("C53958", "F37072", "berry", "STRAWBERRY", "딸기 잼", "Strawberry Jam"),
        ("764C99", "F1B263", "blue", "BLUEBERRY", "블루베리 잼", "Blueberry Jam"),
        ("E67849", "F9C050", "orange", "MARMALADE", "오렌지 마멀레이드", "Orange Marmalade"),
        ("C83D39", "ED7972", "cherry", "CHERRY", "체리 잼", "Cherry Preserve"),
    ]),
    ("jug", "Sunlum", [
        ("FFD957", "6F9C3A", "lemon", "LEMONADE", "레모네이드", "Lemonade"),
        ("EF8C8F", "8B4661", "berry", "BERRY ADE", "딸기 에이드", "Strawberry Ade"),
        ("A7D759", "447358", "lime", "LIMEADE", "라임에이드", "Limeade"),
        ("FFB849", "D96733", "peach", "PEACH ADE", "복숭아 에이드", "Peach Ade"),
    ]),
    ("glass", "Poppyn", [
        ("D1426B", "F8CA87", "cherry", "COLA", "체리 콜라", "Cherry Cola"),
        ("5DA4CD", "FFDF91", "milk", "CREAM", "크림 소다", "Cream Soda"),
        ("B44E94", "F7ADC6", "grape", "GRAPE", "포도 소다", "Grape Soda"),
        ("D7A25F", "FADA8C", "honey", "HONEY", "벌꿀 소다", "Honey Soda"),
    ]),
    ("tea", "Leafli", [
        ("68A580", "285565", "mint", "GREEN TEA", "아이스 녹차", "Iced Green Tea"),
        ("FABC54", "98562D", "lemon", "LEMON TEA", "레몬 홍차", "Lemon Black Tea"),
        ("FC9961", "B95051", "peach", "PEACH TEA", "복숭아 홍차", "Peach Black Tea"),
        ("AD7BA3", "413B62", "grape", "GRAPE TEA", "포도 홍차", "Grape Black Tea"),
    ]),
]


# Zero-based editions that have the closest shell hue within a product line.
# Keep shelf pairing independent of the requested flavors and tactile signals.
CLOSE_PAIRS = [[2,3],[2,3],[0,3],[0,2],[0,1],[0,1],[0,1],[1,3],[0,2],
               [1,3],[0,1],[0,2],[0,3],[0,2],[0,3],[0,3],[0,2],[1,2]]


def emit_catalog():
    rows = [
        dict(shape=shape, name=ko, en=en, brand=brand, ingredient=emblem, body=body, trim=trim)
        for shape, brand, products in LINES
        for body, trim, emblem, caption, ko, en in products
    ]
    assert len(rows) == len({r["name"] for r in rows}) == len({r["en"] for r in rows}) == 72
    content = "extends RefCounted\n\n## Generated by tools/build_grocery_prints.py. Stable SKU order.\nconst ITEMS := [\n"
    content += "".join("\t" + json.dumps(row, ensure_ascii=False) + ",\n" for row in rows)
    assert len({(r["brand"], r["ingredient"]) for r in rows}) == len(rows)
    assert len(CLOSE_PAIRS) == len(ASPECTS) == len(LINES) == 18
    assert all(len(editions) == 4 for _, _, editions in LINES)
    assert len({r["brand"] for r in rows}) == len({r["shape"] for r in rows}) == 18
    assert all(0 <= a < b < 4 for a, b in CLOSE_PAIRS)
    content += "]\n\nconst CLOSE_PAIRS := "+json.dumps(CLOSE_PAIRS)+"\n"
    (ROOT / "scripts/GroceryCatalog.gd").write_text(content, encoding="utf-8", newline="\n")


ASPECTS = [1.05, 1.01, 1.4, 1.83, 1.36, 2.11, 1.17, .78, 1.6, 1.19,
           1.04, .97, .85, 1.22, 1.65, 1.05, 1.12, .9]
INK = "30213F"
CREAM = "FFF4D9"
WHITE = "FFFFFF"
GOLD = "FFCA37"
RED = "EB3949"
LEAF = "55B84F"
TEAL = "02846A"
PINK = "FF8F98"
BROWN = "953E2E"
COCOA = "6B2E29"
K = 3  # Internal supersampling factor.


def hex_rgb(color):
    return tuple(int(color[i:i+2], 16) for i in (0, 2, 4))


def blend(a, b, t):
    return "".join("%02x" % round(x * (1-t) + y*t) for x, y in zip(hex_rgb(a), hex_rgb(b)))


class Pen:
    """Rescalable drawing space. Artwork is authored on a 100-unit tile."""
    def __init__(self, image, x=0, y=0, scale=1):
        self.image = image
        self.d = ImageDraw.Draw(image)
        self.x = x
        self.y = y
        self.s = scale

    def at(self, x, y, factor=1):
        return Pen(self.image, self.x+self.s*x, self.y+self.s*y, self.s*factor)

    def pt(self, x, y):
        return (round((self.x+x*self.s)*K), round((self.y+y*self.s)*K))

    def width(self, width):
        return max(1, round(width * self.s*K))

    def oval(self, x, y, rx, ry, color, border=INK, width=3):
        self.d.ellipse((self.pt(x-rx,y-ry), self.pt(x+rx,y+ry)), "#"+color,
                       "#"+border if border else None, self.width(width))

    def dot(self, x, y, r, color):
        self.oval(x, y, r, r, color, None)

    def rect(self, x, y, w, h, r, color, border=INK, width=3):
        self.d.rounded_rectangle((self.pt(x,y), self.pt(x+w,y+h)), self.width(r),
                                 "#"+color, "#"+border if border else None, self.width(width))

    def line(self, xy, color=INK, width=3, close=False):
        if close:
            xy = list(xy)+[xy[0]]
        self.d.line([self.pt(*pt) for pt in xy], "#"+color, self.width(width), joint="curve")
        for x, y in [xy[0], xy[-1]]:
            self.dot(x, y, width*.5, color)

    def poly(self, xy, color, border=INK, width=3):
        self.d.polygon([self.pt(*pt) for pt in xy], "#"+color)
        if border:
            self.line(xy,border,width,True)

    def burst(self, x, y, r, n, color, border=None, rel=.64, rot=0, width=2):
        coords = []
        for i in range(2*n):
            a = i*math.pi/n + rot
            radius = r*(rel if i%2 else 1)
            coords.append((x+radius*math.sin(a), y-radius*math.cos(a)))
        self.poly(coords,color,border,width)

    def path(self, points, color, border=INK, width=3):
        samples = [points[0]]
        for segment in points[1:]:
            if len(segment) == 2:
                samples.append(segment)
                continue
            x0, y0 = samples[-1]
            x1, y1, x2, y2, x3, y3 = segment
            for i in range(1,11):
                t = i/10
                q = 1-t
                samples.append((q**3*x0 + 3*q*q*t*x1 + 3*q*t*t*x2 + t**3*x3,
                                q**3*y0 + 3*q*q*t*y1 + 3*q*t*t*y2 + t**3*y3))
        if color:
            self.poly(samples,color,border,width)
        else:
            self.line(samples,border,width)

    def face(self, x=50, y=57, scale=1, variant=0, ink=INK):
        p = self.at(x,y,scale)
        for a in [-1,1]:
            if variant%4 == 3 or a > 0 and variant%4 == 1:
                p.line([(12*a,-2), (8*a,0), (12*a,2)],ink,2.7)
            else:
                p.oval(11*a,0,3.1,4.7,ink,None)
                p.dot(11*a-.55,-1.65,1.15,WHITE)
            p.oval(16*a,6,4.3,2.3,PINK,None)
        if variant%4 == 2:
            p.oval(0,5.3,3.9,4.5,ink,None)
            p.oval(0,7,2.5,1.5,PINK,None)
        elif variant%4 == 3:
            p.path([(-5,3),(-4,13,4,13,5,3)],PINK,ink,2)
        else:
            p.path([(-4,4),(-2,9,2,9,4,4)],None,ink,2.3)


def sprig(p, x=50, y=16, scale=1):
    p = p.at(x, y, scale)
    p.path([(0,9),(-4,-4,8,-12,26,-11),(27,1,18,15,0,9)],LEAF)
    p.line([(0,9),(15,0)],TEAL,2)
    p.line([(1,9),(-6,-8)],INK,3.5)


def flavor(p, key, mood=0, smile=False):
    """An edible flavor mark, used at hero scale and as a small garnish."""
    light = False
    if key == "berry":
        p.path([(50,22),(70,5,100,23,84,53),(68,92,51,108,29,75),
                (8,48,4,28,19,20),(30,13,41,17,50,22)],"FF3849")
        p.path([(79,31),(87,51,63,85,47,87),(53,94,63,86,71,73),
                (78,63,92,43,79,31)],"CD1A42",None)
        for i in range(3):
            for j in range(3-i):
                p.oval(28+22*j+11*i,39+17*i,2.3,3.7,"FFE782",None)
        p.poly([(23,8),(43,13),(51,1),(56,15),(78,7),(65,23),(76,29),
                (54,27),(47,35),(44,25),(23,31),(34,20)],"73C856",INK,2.8)
        p.oval(22,33,3,6,WHITE,None)
    elif key in ("orange","lemon","lime"):
        skin, rind = {"orange":("FF8229","FFBA3A"), "lemon":("F9B71A","FFE33A"),
                      "lime":("30AC44","A5E63B")}[key]
        p.oval(50,54,42,42,skin)
        p.dot(50,53,36,CREAM)
        p.dot(50,53,31,rind)
        for j in range(8):
            a = math.pi*j/4
            p.line([(50,53),(50+32*math.cos(a),53+32*math.sin(a))],CREAM,3)
        p.dot(50,53,5,CREAM)
        p.line([(22,45),(25,39),(30,35)],WHITE,2)
        sprig(p,50,14,.9)
    elif key in ("apple","peach","mango","potato"):
        body = dict(apple="98D941", peach="FFA891", mango="FFC634", potato="ECA551")[key]
        if key in ("apple","peach"):
            p.path([(50,25),(25,10,-3,32,14,67),(26,97,40,88,50,86),
                    (72,104,95,68,89,42),(85,21,66,16,50,25)],body)
            if key == "peach":
                p.path([(51,26),(26,39,32,79,51,85)],None,"ED7163",4)
            sprig(p)
        else:
            p.path([(51,14),(90,2,106,71,65,86),(47,95,15,91,10,71),
                    (5,53,34,57,37,33),(39,23,42,18,51,14)],body)
            if key == "mango":
                p.path([(39,38),(48,7,81,15,82,41),(65,26,49,39,39,38)],"FF893F",None)
                sprig(p,51,11,.85)
            else:
                for x,y in [(25,69),(53,39),(77,56),(65,74)]:
                    p.dot(x,y,3,"BE6937")
        p.oval(29 if key in ("apple","peach") else 53,35,6.2,4.1,WHITE,None)
    elif key in ("grape","blue","cherry"):
        body = dict(grape="AB68F0", blue="737BE6", cherry="EB2848")[key]
        if key == "cherry":
            for n in (-1,1):
                p.path([(49,9),(50,36,45+26*n,36,50+23*n,54)],None,INK,5)
            for x,y in [(28,67),(72,59)]:
                p.oval(x,y,24,24,body)
                p.oval(x-8,y-10,6,4,WHITE,None)
        else:
            dots = [(49,73,21),(32,50,21),(69,50,21),(20,31,16),(51,30,20),(80,30,16)]
            if key == "blue":
                dots = [(31,43,26),(67,40,26),(50,66,28)]
            for x,y,r in dots:
                p.oval(x,y,r,r,body)
                p.oval(x-r*.34,y-r*.4,r*.26,r*.16,WHITE,None)
                if key == "blue":
                    p.burst(x+7,y-2,10,5,"37377C",None,.52)
        sprig(p,53,10,.91)

    elif key == "banana":
        p.path([(8,52),(42,74,69,54,70,17),(77,15),(81,5),(90,9),
                (85,22),(94,88,32,109,8,59)],"FFDC38")
        p.path([(19,64),(46,80,72,56,79,34)],None,"FB9133",4)
        p.line([(9,52),(12,60)],COCOA,6)
    elif key in ("mint","vanilla"):
        p.path([(48,84),(8,69,7,32,17,10),(63,25,62,55,48,84)],"53C68C")
        p.path([(49,84),(34,48,63,30,91,28),(94,47,88,81,49,84)],"9BDA46")
        p.line([(46,90),(48,76),(30,38)],TEAL,4)
        p.line([(48,79),(76,46)],TEAL,4)
        if key == "vanilla":
            for n in range(5):
                a = math.pi*2*n/5
                p.oval(47+math.sin(a)*22,44+math.cos(a)*22,16,16,CREAM,INK,2)
            p.dot(47,44,15,"FFB830")
    elif key == "chilli":
        p.path([(8,78),(54,76,36,37,56,22),(77,7,92,27,79,55),
                (63,87,29,91,8,78)],RED)
        p.path([(76,19),(76,14,84,4,91,9),(86,13,83,16,84,26),
                (85,37),(73,32),(68,39),(65,25),(53,23)],LEAF)
        p.oval(58,37,3.5,6,WHITE,None)
    elif key == "cheese":
        p.poly([(9,43),(52,14),(91,35),(91,76),(9,83)],"FFD23D")
        p.poly([(9,43),(52,14),(91,35),(45,49)],"FFEF8D")
        p.poly([(45,49),(91,35),(91,76),(45,80)],"FFAE1F")
        for x,y,r in [(37,31,6),(59,27,4),(24,58,6),(37,69,5),(57,61,4),(76,51,7),(83,67,4)]:
            p.dot(x,y,r,"DE7420")
    elif key == "choco":
        p.rect(16,9,68,82,6,COCOA)
        for i in [20,52]:
            for j in [13,52]:
                p.rect(i,j,28,35,4,"A35A36",INK,2.4)
                p.line([(i+5,j+10),(i+5,j+5),(i+19,j+5)],"E2A674",3)
        light = True
    elif key in ("cookie","butter","almond"):
        if key == "almond":
            p.path([(42,85),(2,74,32,20,73,8),(79,60,65,92,42,85)],"D9703D")
            p.path([(38,70),(31,46,51,30,63,24)],None,"FFD584",5)
            p.path([(48,77),(60,68,64,44,65,35)],None,BROWN,3)
        else:
            p.burst(50,50,45,12,"C56829",INK,.89,0,3)
            p.dot(50,47,37,"FFBC4B" if key=="cookie" else "FFDA69")
            for x,y,r in [(35,23,6),(72,33,7),(31,47,5),(64,71,6),(42,71,4),(20,64,3),(51,36,4)]:
                p.dot(x,y,r,COCOA if key=="cookie" else "E99933")
    elif key == "honey":
        p.path([(50,4),(42,33,14,42,16,62),(19,100,83,99,84,63),
                (85,39,60,25,50,4)],"FFB428")
        p.path([(27,58),(27,69,29,75,44,78)],None,CREAM,6)
    elif key in ("milk","salt"):
        if key == "milk":
            p.path([(50,5),(35,34,15,46,15,61),(15,102,85,102,85,61),
                    (85,45,64,27,50,5)],WHITE)
            p.path([(25,56),(24,71,32,78,43,79)],None,"83D2FF",5)
            p.oval(9,34,6,8,WHITE,INK,2)
            p.oval(83,22,5,7,WHITE,INK,2)
        else:
            p.poly([(6,69),(34,23),(43,31),(61,8),(91,55),(73,84),(21,84)],"AFDDFF")
            p.poly([(6,69),(34,42),(55,62),(73,43),(91,55),(73,84),(21,84)],WHITE)
            p.burst(73,28,22,4,WHITE,"5196CC",.2)
    elif key in ("garlic","onion"):
        p.path([(40,7),(49,43,8,22,8,60),(7,84,30,93,50,87),
                (96,95,110,48,71,34),(60,27,55,17,61,7)],
               CREAM if key=="garlic" else "F1ADDA")
        p.path([(44,29),(20,52,26,73,36,82)],None,"A76696",3)
        p.path([(57,29),(73,53,77,70,63,82)],None,"A76696",3)
    elif key == "mushroom":
        p.rect(31,37,38,53,13,CREAM)
        p.path([(6,48),(17,-5,85,-7,94,49),(103,65,53,51,30,56),
                (12,61,2,56,6,48)],"BF6037")
        p.oval(37,29,7,8,CREAM,None)
        p.dot(73,37,6,CREAM)
    elif key == "shrimp":
        p.path([(44,70),(5,87,-2,27,33,14),(72,-2,108,37,78,72),
                (68,54),(63,42,46,45,50,60),(58,73,71,77,87,85),(47,91)],"FF9971")
        for x in [25,44,63]:
            p.line([(x,18),(x+10,37)],"DE4537",5)
    else:
        raise ValueError(key)
    if smile:
        if key == "cherry":
            p.face(28,66,.72,mood)
        else:
            p.face(50,59,1,mood,CREAM if light else INK)


def hero(p,shape,mark,edition,body,trim):
    """Sketch a separate character and food silhouette for each range."""
    garnish = (70, 54, .44)
    p.oval(50,93,36,4,blend(body,INK,.36),None)
    if shape == "carton":
        # Dairy calf and mini flavor.
        for x in [27,67]:
            p.oval(x,16,8,11,GOLD)
        p.oval(12,37,18,11,INK)
        p.oval(13,37,11,6,PINK,None)
        p.oval(82,37,18,11,INK)
        p.oval(81,37,11,6,PINK,None)
        p.rect(9,15,76,73,32,WHITE)
        p.path([(13,36),(13,23,27,14,36,17),(35,44,13,44,13,36)],INK,None)
        p.path([(62,18),(79,24,85,36,81,46),(70,50,56,34,62,18)],INK,None)
        p.oval(46,72,29,17,"F3A3A5")
        p.face(46,45,1.22,edition)
        p.oval(36,70,2.4,3.6,BROWN,None)
        p.oval(55,70,2.4,3.6,BROWN,None)
        garnish = (68, 49, .47)
    elif shape == "cup":
        p.path([(10,53),(3,34,42,34,37,18),(34,11,26,9,24,4),
                (85,8,71,31,87,37),(96,40,102,53,82,65),(20,66)],WHITE)
        p.path([(18,43),(39,44,56,34,58,26)],None,"9ADFE6",4)
        p.path([(23,43),(20,14,83,0,88,48)],blend(body,CREAM,.65),None)
        flavor(p.at(20,0,.63),mark)
        p.poly([(10,50),(90,50),(76,89),(24,89)],CREAM)
        p.rect(5,44,90,12,5,trim)
        p.face(50,69,1.08,edition)
        return
    elif shape == "tub":
        p.poly([(18,45),(78,45),(55,94),(45,94)],"FFAD3C")
        for x in [35,46]:
            p.line([(x,67),(x+17,84)],"B96229",2.6)
            p.line([(x,76),(x+14,62)],"B96229",2.6)
        p.path([(12,39),(15,-8,77,-9,84,36),(102,46,84,64,72,56),
                (59,80,53,48,40,59),(36,76,23,75,22,57),
                (4,65,-6,48,12,39)],blend(body,WHITE,.38))
        p.path([(18,24),(24,16,36,13,42,15)],None,WHITE,5)
        for x,y in [(32,18),(57,19),(70,27),(21,36)]:
            p.line([(x,y),(x+4,y+2)],COCOA if edition in (0,3) else trim,3.8)
        p.face(46,39,1.23,edition)
        garnish = (70, 45, .49)
    elif shape == "cheese":
        p.oval(23,19,15,15,"FFCE8E")
        p.oval(76,19,15,15,"FFCE8E")
        p.dot(23,19,7,PINK)
        p.dot(76,19,7,PINK)
        p.oval(48,45,34,31,"FFF7D8")
        p.face(47,37,1.03,edition)
        p.dot(47,44,3.1,INK)
        p.line([(24,45),(4,41)],INK,2)
        p.line([(24,50),(6,53)],INK,2)
        flavor(p.at(-1,35,.70),"cheese")
        p.oval(19,58,7,5,CREAM)
        garnish = (52, 37, .61)
    elif shape == "pudding":
        p.oval(49,80,47,15,WHITE)
        p.path([(10,71),(17,28),(18,10,74,9,78,25),(87,72),
                (88,90,6,90,10,71)],"FFDA73" if edition==0 else blend(body,CREAM,.47))
        p.path([(17,34),(17,2,78,3,79,31),(80,48,70,52,66,39),
                (60,26,55,47,42,37),(35,34,31,59,24,50),(19,44,15,45,17,34)],
               "B85824" if edition==0 else trim,INK,2.6)
        p.path([(25,23),(36,17,48,17,58,18)],None,"FFEBA2",3.5)
        p.face(47,59,1.2,edition)
        garnish = (59, -2, .43)
    elif shape == "butter":
        p.path([(15,38),(-12,8,31,0,43,13),(56,-5,97,5,86,41),
                (80,48),(80,87),(17,87)],"CC6B31")
        p.path([(21,36),(5,14,32,12,45,18),(65,7,92,22,72,37),
                (72,78),(24,78)],"FFDB83",BROWN,2)
        p.poly([(31,21),(63,18),(64,39),(34,43)],"FFDB23",INK,2.5)
        p.line([(34,23),(59,21)],WHITE,3)
        p.face(45,56,1.07,edition)
        garnish = (56,49,.53)
    elif shape == "bag":
        for x,y in [(25,29),(59,23),(72,43),(26,50)]:
            p.oval(x,y,23,16,"F9AC27")
            p.path([(x-21,y+1),(x-15,y-17,x+10,y-22,x+21,y+1),
                    (x+17,y-2,x+1,y+22,x-21,y+1)],"FFE375",None)
            p.line([(x-8,y-7),(x+6,y+6)],"F5B243",2.4)
        p.path([(5,55),(37,46,48,13,87,56),(104,90,31,106,5,55)],"FFD345")
        p.path([(5,55),(15,90,53,93,60,82),(41,107,7,86,5,55)],"F7A733")
        p.face(45,59,1.16,edition)
        garnish = (68,34,.5)
    elif shape == "cereal":
        p.path([(14,50),(-10,4,15,17,29,29),(47,42,25,1,46,4),
                (66,6,40,29,60,29),(95,-2,97,19,87,50)],WHITE)
        for i,(x,y) in enumerate([(17,16),(60,9),(81,30),(22,39),(45,36),(64,35)]):
            p.oval(x,y,10,10,[GOLD,RED,"8DC349"][i%3])
            p.dot(x,y,3,WHITE)
        p.path([(3,44),(93,44),(88,110,12,110,3,44)],blend(trim,WHITE,.18))
        p.rect(1,42,96,11,5,CREAM)
        p.face(46,67,1.26,edition,WHITE)
        garnish = (61,37,.48)
    elif shape == "tin":
        flavor(p.at(7,7,.94),"cookie" if edition==0 else "butter",edition,True)
        garnish = (61,39,.5)
    elif shape == "pouch":
        color=blend(body,WHITE,.3)
        p.oval(22,18,16,16,color)
        p.oval(68,18,16,16,color)
        p.rect(21,48,51,43,16,color)
        p.oval(45,38,36,30,color)
        p.oval(15,71,12,14,color)
        p.oval(22,84,13,11,color)
        p.oval(67,84,13,11,color)
        p.oval(41,46,12,9,CREAM,None)
        p.face(41,35,1,edition)
        p.dot(41,43,3.3,INK)
        p.oval(23,24,5,4,WHITE,None)
        garnish = (50,38,.6)
    elif shape == "noodles":
        p.line([(42,44),(80,-3)],INK,5)
        p.line([(49,47),(97,8)],INK,5)
        p.oval(49,51,45,14,RED)
        for i in range(4):
            x = 18+i*10
            p.path([(x,52),(x+20,33,x-3,20,x+12,13),(x+17,9,x+25,13,x+32,9)],
                   None,INK,9)
            p.path([(x,52),(x+20,33,x-3,20,x+12,13),(x+17,9,x+25,13,x+32,9)],
                   None,GOLD,5)
        p.path([(3,47),(7,112,90,109,96,47),(87,59,18,62,3,47)],CREAM)
        p.face(47,69,1.03,edition)
        garnish = (55, 11, .58)
    elif shape == "bar":
        p.rect(9,12,76,79,13,"B4663F")
        p.rect(14,17,57,50,9,"74362E",INK,2.5)
        p.path([(20,37),(17,21,25,20,38,22)],None,"DF8850",4)
        p.face(40,42,1.21,edition,CREAM)
        p.poly([(8,74),(25,61),(43,73),(64,55),(85,69),(85,89),(9,89)],"DCE9FB")
        p.rect(6,79,84,16,4,trim)
        garnish = (52,33,.56)
    elif shape == "glass":
        # Retro soda cap and fruit flash.
        p.burst(44,52,44,14,WHITE,INK,.87,0,3.3)
        p.oval(44,52,32,32,trim,INK,2)
        p.face(44,49,1.2,edition)
        garnish = (61,41,.54)
    elif shape == "soda":
        p.burst(50,53,54,10,blend(body,WHITE,.4),CREAM,.70,.12,2.2)
        flavor(p,mark,edition,True)
        return
    elif shape == "jug":
        p.burst(49,52,52,12,"FFDD47",INK,.80,.17,2.8)
        p.oval(49,52,35,35,"FFBF33",INK,2.8)
        p.face(47,51,1.31,edition)
        garnish = (58,39,.58)
    elif shape == "tea":
        p.path([(48,93),(-10,94,2,63,0,33),(37,36,38,65,48,93)],LEAF,TEAL,3)
        p.path([(48,95),(109,94,89,60,102,39),(70,47,51,66,48,95)],"ACD556",TEAL,3)
        flavor(p.at(9,1,.82),mark,edition,True)
        return
    elif shape == "bottle":
        p.path([(27,88),(-12,69,-22,16,-5,28),(11,44,20,49,17,13),
                (18,0,37,3,42,39),(62,77,112,3,110,30),
                (120,57,92,88,27,88)],WHITE,trim,3)
        flavor(p,mark,edition,True)
        return
    elif shape == "jar":
        flavor(p,mark,edition,True)
        return
    else:
        raise ValueError(shape)
    flavor(p.at(*garnish),mark)


def lettering(p, x, y, w, h, text, fill, stroke=INK, outline=4, angle=0, style=0, mount=None):
    """Draw an original wordmark using the project's OFL typeface."""
    font = ImageFont.truetype(FONT, 150)
    edge = round(150*outline/h) if outline else 0
    edge = min(edge, 18)
    depth = 16 if style else 0
    m = font.getbbox(text)
    margin = edge + (9 if style else 0)
    tile = Image.new("RGBA",(m[2]-m[0]+2*margin+1,m[3]-m[1]+2*margin+depth+2))
    draw = ImageDraw.Draw(tile)
    xy = (margin-m[0],margin-m[1])
    if style:
        for dy in [depth,0]:
            draw.text((xy[0],xy[1]+dy), text, font=font, fill="#"+stroke,
                      stroke_width=edge+9, stroke_fill="#"+(mount or CREAM))
        draw.text((xy[0],xy[1]+depth),text,font=font,fill="#"+stroke,
                  stroke_width=edge,stroke_fill="#"+stroke)
    draw.text(xy,text,font=font,fill="#"+fill,stroke_width=edge,stroke_fill="#"+stroke)
    tile = tile.resize((round(w*K),round(h*K)), Image.Resampling.LANCZOS)
    if angle:
        tile = tile.rotate(angle, resample=Image.Resampling.BICUBIC, expand=True)
    xx, yy = p.pt(x,y)
    p.image.paste(tile,(xx-tile.width//2,yy-tile.height//2),tile)


def ground(p,w,shape,body,trim,variant):
    pale = blend(body,CREAM,.54)
    deep = blend(body,INK,.2)
    if shape in ("cereal","bag","jug","soda"):
        # Radial candy-paper rays, trimmed at the package edge.
        for i in range(15):
            theta = i*2*math.pi/15+.08*variant
            points = [(w*.5,173)]
            for a in [theta,theta+.15]:
                points.append((w*.5+w*math.sin(a),173-w*math.cos(a)))
            p.poly(points,blend(body, CREAM, .25),None)
    elif shape in ("cup","pudding","pouch","bottle"):
        for row in range(10):
            for col in range(int(w/39)+1):
                x, y = col*39+(row%2)*20, row*34+8
                p.dot(x,y,7,blend(body,CREAM,.28))
        p.path([(0,203),(w*.28,157,w*.78,291,w,183),(w,320),(0,320)],CREAM,None)
    elif shape in ("jar","butter","tin"):
        for i in range(0,int(w),47):
            p.rect(i,0,23.5,320,0,blend(body,CREAM,.58),None)
        for i in range(0,320,47):
            for j in range(0,int(w),47):
                p.rect(j,i,23.5,23.5,0,blend(body,CREAM,.93),None)
                p.rect(j+23.5,i,23.5,23.5,0,blend(body,CREAM,.58),None)
        if shape=="tin":
            p.rect(0,18,w,284,0,body,CREAM,6)
        else:
            p.rect(w*.04,28,w*.92,264,67,CREAM,INK,5)
            p.rect(w*.059,38,w*.882,244,58,CREAM,trim,4)
    elif shape in ("cheese","bar","noodles","glass"):
        for i in range(-350,int(w),41):
            p.line([(i,320),(i+295,0)],blend(body,CREAM,.16),19)
        if shape == "cheese":
            for x,y in [(56,132),(w-42,227),(w*.4,76),(111,260),(w*.74,137)]:
                p.dot(x,y,24,deep)
                p.dot(x+1,y+5,20,blend(body,trim,.27))
        if shape == "glass":
            p.line([(0,137),(w,73)],CREAM,116)
            p.line([(0,48),(w,-16)],CREAM,8)
            p.line([(0,69),(w,5)],CREAM,5)
        if shape == "noodles":
            p.rect(0,224,w,96,0,INK,None)
            p.rect(0,218,w,7,0,CREAM,None)
    elif shape in ("carton","tub","tea"):
        p.path([(0,160),(w*.18,55,w*.7,211,w,100),(w,320),(0,320)],CREAM,None)
        p.path([(0,259),(w*.3,216,w*.55,298,w,232),(w,320),(0,320)],body,None)
        if shape == "carton":
            for x,y,s in [(12,141,.71),(w-18,197,.52),(w*.7,308,.83),(44,260,.55)]:
                a = p.at(x,y,s)
                a.path([(9,-53),(65,-46,34,-2,55,21),(62,64,-25,43,-31,15),
                        (-67,-13,-35,-61,9,-53)],blend(body,INK,.3),None)
        if shape == "tea":
            for x, y in [(w*.06,146),(w*.75,219),(0,247)]:
                sprig(p.at(x,y,.68),0,0,2)
    for i in range(3):
        x = w*[.12,.86,.10][i]
        y = [104,183,231][i]
        if shape in ("soda","bottle","glass","cup","pouch"):
            p.oval(x,y,14,14,pale,CREAM,3)
            p.dot(x-5,y-5,3,WHITE)
            p.dot(x+17,y-21,5,CREAM)
        elif shape not in ("butter","jar"):
            p.burst(x,y,18,4,CREAM,None,.33,.17)
            p.dot(x+17,y-20,4,pale)


def logo(p,w,shape,brand,body,trim):
    """The same lettering appears on the package and the Head's recipe slip."""
    if shape in ("butter","cheese","tin","jar"):
        logo_ink = INK if shape=="butter" else blend(trim,INK,.35)
        lettering(p,w*.315,138,w*.442,95,brand,WHITE,logo_ink,10,6,1)
        return
    h = 92 if shape in ("bag","pouch","bar","soda","cereal") else 80
    ink = blend(trim,INK,.61)
    tilt = dict(soda=11,glass=9,bag=8,cereal=-6,pouch=5,bottle=6,bar=6,tea=-6,tub=3).get(shape,0)
    if shape=="noodles":
        p.rect(w*.04,10,w*.63,89,35,INK,CREAM,5)
    if shape=="glass":
        lettering(p,w*.35,80,w*.57,h,brand,body,ink,7,tilt,1)
    elif shape=="tea":
        lettering(p,w*.36,67,w*.54,h,brand,CREAM,ink,7,tilt,1)
    else:
        fill = GOLD if shape in ("cereal","bag","bar") else WHITE
        lettering(p,w*.361,61,w*.58,h-6,brand.upper() if shape in ("bag","bar","noodles") else brand,
                  fill,ink,9,tilt,1)


def wordmarks(p,w,shape,brand,body,trim,caption):
    if shape in ("cheese","tin"):
        p.rect(0,112,w*.54,104,0,trim,None)
    logo(p,w,shape,brand,body,trim)
    if shape in ("butter","cheese","tin","jar"):
        x = w*.315
        cap_w = w*.385
        p.rect(x-cap_w*.5,207,cap_w,47,14,INK,None)
        lettering(p,x,231,min(cap_w*.87,len(caption)*17),25,caption,CREAM,INK,0)
        return
    cap_w = min(w*.79, len(caption)*18+43)
    ribbon = trim if shape in ("carton","pudding","cup","tub","pouch","jug") else INK
    if sum(hex_rgb(ribbon))>440:
        ribbon = blend(ribbon,INK,.42)
    if shape in ("cup","pudding","tub"):
        p.rect((w-cap_w)*.5,259,cap_w,49,24,ribbon,CREAM,4)
    elif shape in ("soda","noodles","glass","tea","bag"):
        p.rect(0,259,w,48,0,ribbon,None)
        p.line([(0,259),(w,259)],CREAM,3)
        p.line([(0,307),(w,307)],CREAM,3)
    else:
        p.rect((w-cap_w)*.5,260,cap_w,48,10,ribbon,CREAM,4)
    lettering(p,w*.5,283,cap_w-32,26,caption,CREAM,INK,0)


def render(index):
    model, edition = divmod(index,4)
    shape, brand, editions = LINES[model]
    body, trim, mark, caption, ko, en = editions[edition]
    w, h = round(320*ASPECTS[model]), 320
    canvas = Image.new("RGB",(w*K,h*K),"#"+body)
    p = Pen(canvas)
    ground(p,w,shape,body,trim,edition)
    horizontal = shape in ("cheese","jar","butter","tin")
    cx,cy = (w*.686,164) if horizontal else (w*.5,174)
    hero_size = min(w*.352,210) if horizontal else min(w*.69,178)
    unit = p.at(cx-hero_size/2,cy-hero_size/2,hero_size/100)
    hero(unit,shape,mark,edition,body,trim)
    wordmarks(p,w,shape,brand,body,trim,caption)
    # Keep fronts close to the side/back prints' 480 px ink height. Wide
    # wrappers get a width cap as all 72 mip chains can be resident together.
    scale = min(704/w,480/h)
    label = canvas.resize((round(w*scale),round(h*scale)),Image.Resampling.LANCZOS)
    label.save(LABELS / f"sku_{index:02d}.png",compress_level=6)
    return label


def main():
    emit_catalog()
    LABELS.mkdir(exist_ok=True)
    preview = Image.new("RGB",(8*196,9*149),"#30243B") if "--sheet" in sys.argv else None
    for i in range(72):
        result = render(i)
        if preview is not None:
            result.thumbnail((188,141),Image.Resampling.LANCZOS)
            preview.paste(result,(i%8*196+98-result.width//2,i//8*149+74-result.height//2))
    if preview:
        (ROOT / ".shots").mkdir(exist_ok=True)
        preview.save(ROOT / ".shots/grocery_proofs.jpg",quality=96)


if __name__ == "__main__":
    main()
