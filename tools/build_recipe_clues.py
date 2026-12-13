"""Build the Head's transparent shopping-list fragments.

Run python tools/build_recipe_clues.py [--sheet] with Pillow installed.
Row order, flavor keys and logo lettering come from the packaging source.
"""
import sys

from PIL import Image

from build_grocery_prints import (
    ASPECTS, CREAM, INK, K, LINES, ROOT, WHITE, Pen, flavor, logo, sprig,
)

OUT = ROOT / "assets" / "recipes"
SIZE = 424, 160


def ingredient(p, key):
    # The printed citrus wheels share a silhouette. Show the lime as a wedge
    # so even in grayscale a shopper can distinguish the two recipes.
    if key == "lime":
        p.path([(5,46), (78,15), (116,78,23,118,5,46)], "30AC44")
        p.path([(12,46), (75,20), (103,73,29,102,12,46)], "A5E63B", CREAM, 4)
        for point in [(31,71), (60,70), (80,49)]:
            p.line([(44,34), point], CREAM, 3)
        sprig(p, 39, 19, .82)
    elif key == "butter":
        # A pat of butter distinguishes this recipe from the other cookie tin.
        p.poly([(6,40),(32,19),(94,29),(94,66),(68,84),(6,74)], "FFCF41")
        p.poly([(6,40),(32,19),(94,29),(68,50)], "FFF19B")
        p.poly([(68,50),(94,29),(94,66),(68,84)], "F6AC27")
        p.line([(21,37),(34,27),(74,33)], WHITE, 4)
    else:
        flavor(p, key)
        if key == "peach":
            p.path([(51,26),(26,39,32,79,51,85)], None, "B84551", 4)


def place(canvas, artwork, x, width, height):
    tile = artwork.crop(artwork.getbbox())
    tile.thumbnail((width, height), Image.Resampling.LANCZOS)
    canvas.alpha_composite(tile, (x - tile.width // 2, (canvas.height - tile.height) // 2))


def render_brand(index):
    shape, brand, editions = LINES[index]
    # One stable wordmark for the entire family. Logo tint cannot reveal
    # which recipe to pick. Only the ingredient drawing varies.
    body, trim = editions[0][:2]
    if shape == "glass":
        # The bottle normally uses its shell color as letter fill. Keep the
        # light-on-ink contrast of the other logos on the cream HUD paper.
        body, trim = WHITE, INK
    w = round(320 * ASPECTS[index])
    plate = Image.new("RGBA", (w*K, 256*K))
    logo(Pen(plate, y=20), w, shape, brand, body, trim)
    base = Image.new("RGBA", SIZE)
    place(base, plate, 130, 250, 138)
    assert len({entry[2] for entry in editions}) == 4
    for edition, recipe in enumerate(editions):
        food = Image.new("RGBA", (120*K, 120*K))
        ingredient(Pen(food, 10, 10), recipe[2])
        clue = base.copy()
        place(clue, food, 342, 144, 144)
        yield index*4 + edition, clue


def main():
    OUT.mkdir(exist_ok=True)
    sheet = Image.new("RGB", (8*150, 9*59), "#"+INK) if "--sheet" in sys.argv else None
    for index in range(len(LINES)):
        for sku, clue in render_brand(index):
            clue.save(OUT / f"sku_{sku:02d}.png", optimize=True)
            if sheet:
                proof = Image.new("RGB", SIZE, "#"+CREAM)
                proof.paste(clue, mask=clue)
                sheet.paste(proof.resize((146, 55), Image.Resampling.LANCZOS),
                            (sku%8 * 150 + 2, sku//8 * 59 + 2))
    if sheet:
        (ROOT / ".shots").mkdir(exist_ok=True)
        sheet.save(ROOT / ".shots" / "recipe_proofs.png")
        sheet.convert("L").save(ROOT / ".shots" / "recipe_mono.png")


if __name__ == "__main__":
    main()
