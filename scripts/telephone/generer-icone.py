"""Génère l'icône de l'app « Ma maison » (identité veilleuse, ADR 0013).

Une maison au trait crème dans la pénombre, éclairée de l'intérieur par une
lumière ambre : ce que fait l'app (allumer les lumières de la maison).

Une seule géométrie, sur la grille 108 x 108 des icônes adaptatives Android
(zone sûre : cercle de 66 de diamètre au centre). Le script écrit :
- les calques de l'icône adaptative (vecteurs, Android 8+) et le calque
  monochrome des icônes à thème (Android 13+) ;
- les PNG des anciens Android (mipmap-*) ;
- les icônes et le favicon de la version web.

Usage (Pillow requis) : python scripts/telephone/generer-icone.py
"""

from pathlib import Path

from PIL import Image, ImageChops, ImageDraw, ImageFilter

RACINE = Path(__file__).resolve().parents[2] / "telephone"
RES = RACINE / "android" / "app" / "src" / "main" / "res"
WEB = RACINE / "web"

# Tokens de lib/ui/theme.dart (palette nuit).
NUIT = "#0F1320"
CREME = "#EEE7DA"
AMBRE = "#FFB45E"

# Géométrie (grille 108).
TRAIT = 5.5
TOIT = [(27, 54), (54, 30), (81, 54)]
MURS = [(35, 47), (35, 81), (73, 81), (73, 47)]
LUMIERE = (54, 65)
RAYON_LUMIERE = 7
RAYON_HALO = 19


def _chemin(points):
    tete, *reste = points
    return f"M{tete[0]},{tete[1]} " + " ".join(f"L{x},{y}" for x, y in reste)


def ecrire_vecteurs():
    traits = f"""    <path
        android:pathData="{_chemin(TOIT)}"
        android:strokeColor="{CREME}"
        android:strokeWidth="{TRAIT}"
        android:strokeLineCap="round"
        android:strokeLineJoin="round" />
    <path
        android:pathData="{_chemin(MURS)}"
        android:strokeColor="{CREME}"
        android:strokeWidth="{TRAIT}"
        android:strokeLineCap="round"
        android:strokeLineJoin="round" />
"""
    x, y = LUMIERE

    def cercle(r):
        return f"M{x - r},{y} a{r},{r} 0 1,0 {2 * r},0 a{r},{r} 0 1,0 {-2 * r},0 Z"

    entete = """<?xml version="1.0" encoding="utf-8"?>
<!-- Généré par scripts/telephone/generer-icone.py : ne pas modifier à la main. -->
<vector xmlns:android="http://schemas.android.com/apk/res/android"
    xmlns:aapt="http://schemas.android.com/aapt"
    android:width="108dp"
    android:height="108dp"
    android:viewportWidth="108"
    android:viewportHeight="108">
"""
    avant_plan = (
        entete
        + f"""    <path android:pathData="{cercle(RAYON_HALO)}">
        <aapt:attr name="android:fillColor">
            <gradient
                android:type="radial"
                android:centerX="{x}"
                android:centerY="{y}"
                android:gradientRadius="{RAYON_HALO}"
                android:startColor="#A6FFB45E"
                android:endColor="#00FFB45E" />
        </aapt:attr>
    </path>
"""
        + traits
        + f"""    <path
        android:pathData="{cercle(RAYON_LUMIERE)}"
        android:fillColor="{AMBRE}" />
</vector>
"""
    )
    monochrome = (
        entete.replace('    xmlns:aapt="http://schemas.android.com/aapt"\n', "")
        + traits.replace(CREME, "#FFFFFFFF")
        + f"""    <path
        android:pathData="{cercle(RAYON_LUMIERE)}"
        android:fillColor="#FFFFFFFF" />
</vector>
"""
    )
    (RES / "drawable").mkdir(parents=True, exist_ok=True)
    (RES / "drawable" / "ic_launcher_foreground.xml").write_text(avant_plan, encoding="utf-8")
    (RES / "drawable" / "ic_launcher_monochrome.xml").write_text(monochrome, encoding="utf-8")
    (RES / "values").mkdir(parents=True, exist_ok=True)
    (RES / "values" / "ic_launcher_background.xml").write_text(
        '<?xml version="1.0" encoding="utf-8"?>\n'
        "<!-- Généré par scripts/telephone/generer-icone.py. -->\n"
        f'<resources>\n    <color name="ic_launcher_background">{NUIT}</color>\n</resources>\n',
        encoding="utf-8",
    )
    (RES / "mipmap-anydpi-v26").mkdir(parents=True, exist_ok=True)
    (RES / "mipmap-anydpi-v26" / "ic_launcher.xml").write_text(
        """<?xml version="1.0" encoding="utf-8"?>
<!-- Généré par scripts/telephone/generer-icone.py. -->
<adaptive-icon xmlns:android="http://schemas.android.com/apk/res/android">
    <background android:drawable="@color/ic_launcher_background" />
    <foreground android:drawable="@drawable/ic_launcher_foreground" />
    <monochrome android:drawable="@drawable/ic_launcher_monochrome" />
</adaptive-icon>
""",
        encoding="utf-8",
    )


def _hex(c, alpha=255):
    c = c.lstrip("#")
    return tuple(int(c[i : i + 2], 16) for i in (0, 2, 4)) + (alpha,)


def dessiner(taille, *, zoom=1.0, forme="carre_arrondi"):
    """Rend l'icône en PNG. zoom > 1 recadre sur le motif (icônes non masquées)."""
    sur = 8  # suréchantillonnage pour l'anticrénelage
    t = taille * sur
    echelle = t / 108 * zoom
    decalage = t / 2 - 54 * echelle

    def p(x, y):
        return (decalage + x * echelle, decalage + y * echelle)

    fond = Image.new("RGBA", (t, t), (0, 0, 0, 0))
    masque = Image.new("L", (t, t), 0)
    dm = ImageDraw.Draw(masque)
    if forme == "carre_arrondi":
        dm.rounded_rectangle((0, 0, t - 1, t - 1), radius=int(t * 0.22), fill=255)
    elif forme == "cercle":
        dm.ellipse((0, 0, t - 1, t - 1), fill=255)
    else:
        dm.rectangle((0, 0, t, t), fill=255)
    fond.paste(Image.new("RGBA", (t, t), _hex(NUIT)), mask=masque)

    # Halo : disque ambre flouté.
    halo = Image.new("RGBA", (t, t), (0, 0, 0, 0))
    cx, cy = p(*LUMIERE)
    r = RAYON_HALO * echelle * 0.75
    ImageDraw.Draw(halo).ellipse((cx - r, cy - r, cx + r, cy + r), fill=_hex(AMBRE, 170))
    halo = halo.filter(ImageFilter.GaussianBlur(RAYON_HALO * echelle * 0.35))
    fond = Image.alpha_composite(fond, halo)

    d = ImageDraw.Draw(fond)
    largeur = round(TRAIT * echelle)
    for ligne in (TOIT, MURS):
        pts = [p(*q) for q in ligne]
        d.line(pts, fill=_hex(CREME), width=largeur, joint="curve")
        for x, y in (pts[0], pts[-1]):
            d.ellipse((x - largeur / 2, y - largeur / 2, x + largeur / 2, y + largeur / 2), fill=_hex(CREME))
    r = RAYON_LUMIERE * echelle
    d.ellipse((cx - r, cy - r, cx + r, cy + r), fill=_hex(AMBRE))

    # Recoupe le halo hors de la forme.
    fond.putalpha(_min_alpha(fond, masque))
    return fond.resize((taille, taille), Image.LANCZOS)


def _min_alpha(img, masque):
    return ImageChops.multiply(img.getchannel("A"), masque)


def ecrire_png():
    for dossier, taille in {"mdpi": 48, "hdpi": 72, "xhdpi": 96, "xxhdpi": 144, "xxxhdpi": 192}.items():
        dessiner(taille, zoom=1.3).save(RES / f"mipmap-{dossier}" / "ic_launcher.png", optimize=True)
    icones = WEB / "icons"
    for taille in (192, 512):
        dessiner(taille, zoom=1.3).save(icones / f"Icon-{taille}.png", optimize=True)
        dessiner(taille, forme="plein").save(icones / f"Icon-maskable-{taille}.png", optimize=True)
    dessiner(32, zoom=1.4).save(WEB / "favicon.png", optimize=True)


if __name__ == "__main__":
    ecrire_vecteurs()
    ecrire_png()
    print("Icône générée dans", RACINE)
