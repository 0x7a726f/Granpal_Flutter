"""Makes the GranPal app icons from the logo (assets/images/granpal_logo.jpg).

Run from the project folder:  python3 tool/make_app_icons.py
Needs Pillow (pip install pillow). Not part of the app build: run it again
only when the logo changes, then commit the generated pictures.

What it makes:
- Android adaptive icon (Android 8+): ic_launcher_foreground.png in every
  mipmap folder. The background layer is the colour granpal_background
  (#FFFAF4) in res/values/colors.xml, set in mipmap-anydpi-v26/ic_launcher.xml.
- Android icon for older phones (Android 7): round ic_launcher.png.
- Web preview icons and favicon.

Only the picture (house and two people) is used, not the "GranPal" text:
Android writes the app name under the icon, and the text would be too small
to read. The logo's white background becomes the app background #FFFAF4, so
the icon sits on the start-up screen without a visible edge.
"""

from pathlib import Path

from PIL import Image, ImageDraw

ROOT = Path(__file__).resolve().parent.parent
LOGO = ROOT / 'assets/images/granpal_logo.jpg'
RES = ROOT / 'android/app/src/main/res'
WEB = ROOT / 'web'

BACKGROUND = (255, 250, 244)  # bg/screen, Figma granpal/ui/background
DENSITIES = {'mdpi': 1, 'hdpi': 1.5, 'xhdpi': 2, 'xxhdpi': 3, 'xxxhdpi': 4}

# Android adaptive icons are 108 dp; launchers may cut everything outside a
# 66 dp circle in the middle. The picture stays within a 28 dp radius, which
# also leaves a margin like the other icons on the phone.
ADAPTIVE_DP = 108
VISIBLE_DP = 72
SAFE_RADIUS_DP = 28
LEGACY_DP = 48


def load_picture():
    """The logo picture without its text, on the app background colour."""
    logo = Image.open(LOGO).convert('RGB')
    width, height = logo.size
    px = logo.load()
    paper = px[5, 5]

    def ink(c):
        return max(abs(c[i] - paper[i]) for i in range(3)) > 12

    # The picture is the first block of rows with ink; the text comes after
    # a gap of empty rows.
    rows = [y for y in range(height) if any(ink(px[x, y]) for x in range(0, width, 2))]
    top = rows[0]
    bottom = top
    for y in rows[1:]:
        if y - bottom > 20:
            break
        bottom = y
    cols = [x for x in range(width) if any(ink(px[x, y]) for y in range(top, bottom + 1, 2))]
    picture = logo.crop((cols[0], top, cols[-1] + 1, bottom + 1))

    # White paper (with JPEG noise) becomes exactly #FFFAF4; every other
    # colour is warmed by the same small amount, so the white outlines
    # between the people match the background.
    out = picture.copy()
    p = out.load()
    for y in range(out.height):
        for x in range(out.width):
            c = p[x, y]
            if max(abs(c[i] - paper[i]) for i in range(3)) <= 4:
                p[x, y] = BACKGROUND
            else:
                p[x, y] = tuple(min(255, round(c[i] * BACKGROUND[i] / paper[i])) for i in range(3))
    return out, picture, paper, ink


def content_radius(picture, paper, ink):
    """Farthest ink pixel from the picture's centre, in source pixels."""
    px = picture.load()
    cx, cy = (picture.width - 1) / 2, (picture.height - 1) / 2
    best = 0.0
    for y in range(0, picture.height, 2):
        for x in range(0, picture.width, 2):
            if ink(px[x, y]):
                best = max(best, ((x - cx) ** 2 + (y - cy) ** 2) ** 0.5)
    return best


def compose(picture, radius_src, size_px, radius_px):
    """The picture centred on a square of the background colour, scaled so
    its farthest pixel is radius_px from the centre."""
    scale = radius_px / radius_src
    w = max(1, round(picture.width * scale))
    h = max(1, round(picture.height * scale))
    canvas = Image.new('RGB', (size_px, size_px), BACKGROUND)
    canvas.paste(picture.resize((w, h), Image.LANCZOS), ((size_px - w) // 2, (size_px - h) // 2))
    return canvas


def round_icon(square, size_px):
    """A round icon (transparent corners), drawn large and scaled down so the
    circle edge is smooth."""
    big = square.resize((size_px * 4, size_px * 4), Image.LANCZOS).convert('RGBA')
    mask = Image.new('L', big.size, 0)
    ImageDraw.Draw(mask).ellipse((0, 0, big.width - 1, big.height - 1), fill=255)
    big.putalpha(mask)
    return big.resize((size_px, size_px), Image.LANCZOS)


def main():
    picture, original, paper, ink = load_picture()
    radius = content_radius(original, paper, ink)

    for folder, density in DENSITIES.items():
        target = RES / f'mipmap-{folder}'
        size = round(ADAPTIVE_DP * density)
        compose(picture, radius, size, SAFE_RADIUS_DP * density).save(
            target / 'ic_launcher_foreground.png', optimize=True)
        # Older phones: what a round launcher shows of the adaptive icon
        # (its middle 72 dp), as a round picture.
        visible = round(VISIBLE_DP * density * 4)
        square = compose(picture, radius, visible, SAFE_RADIUS_DP * density * 4)
        round_icon(square, round(LEGACY_DP * density)).save(
            target / 'ic_launcher.png', optimize=True)

    # Web: round icons, and maskable ones whose picture stays inside the
    # middle 80 % circle that browsers keep.
    for size in (192, 512):
        square = compose(picture, radius, size * 4, size * 4 * SAFE_RADIUS_DP / VISIBLE_DP)
        round_icon(square, size).save(WEB / f'icons/Icon-{size}.png', optimize=True)
        compose(picture, radius, size, size * 0.38).save(
            WEB / f'icons/Icon-maskable-{size}.png', optimize=True)
    square = compose(picture, radius, 64 * 4, 64 * 4 * SAFE_RADIUS_DP / VISIBLE_DP)
    round_icon(square, 64).resize((16, 16), Image.LANCZOS).save(WEB / 'favicon.png', optimize=True)
    print(f'Picture {original.width} x {original.height} px, radius {radius:.0f} px: icons written.')


if __name__ == '__main__':
    main()
